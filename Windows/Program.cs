using System.Diagnostics;
using System.Security.Cryptography;
using System.Globalization;
using System.Net;
using NAudio.CoreAudioApi;
using Windows.Media.Control;
using Windows.Storage.Streams;
using Session = Windows.Media.Control.GlobalSystemMediaTransportControlsSession;

if (!OperatingSystem.IsWindowsVersionAtLeast(10, 0, 19041)) {
    Console.Error.WriteLine("Clickwheel requires Windows 10 version 2004 or newer.");
    return;
}

const string origin = "http://127.0.0.1:18765";
var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
var manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
var builder = WebApplication.CreateBuilder(args);
builder.Logging.ClearProviders();
builder.WebHost.ConfigureKestrel(o => o.Listen(IPAddress.Loopback, 18765));
var app = builder.Build();
var files = new Dictionary<string, string> {
    ["/"]="text/html; charset=utf-8", ["/app.js"]="text/javascript", ["/app.css"]="text/css",
    ["/app.webmanifest"]="application/manifest+json", ["/icon.png"]="image/png",
    ["/icon-256.png"]="image/png", ["/silver.png"]="image/png", ["/graphite.png"]="image/png"
};

app.Use(async (context, next) => {
    var req = context.Request;
    if (req.Host.Value != "127.0.0.1:18765") { context.Response.StatusCode=403; return; }
    var h = context.Response.Headers;
    h["Cache-Control"]="no-store";
    h["Content-Security-Policy"]="default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'";
    h["Referrer-Policy"]="no-referrer";
    h["Cross-Origin-Resource-Policy"]="same-origin";
    h["X-Content-Type-Options"]="nosniff";
    if (req.Method == "GET" && files.TryGetValue(req.Path.Value ?? "",out var type)) {
        context.Response.ContentType=type;
        var name = req.Path == "/" ? "index.html" : req.Path.Value![1..];
        await context.Response.SendFileAsync(Path.Combine(AppContext.BaseDirectory,"web",name));
        return;
    }
    if (req.Method!="POST" || req.Headers.Origin.ToString()!=origin || req.Headers["X-Clickwheel"].ToString()!=token) {
        context.Response.StatusCode=403; return;
    }
    await next(context);
});

Session? Spotify() => manager.GetSessions().FirstOrDefault(s =>
    s.SourceAppUserModelId.Contains("Spotify",StringComparison.OrdinalIgnoreCase));

string? artKey=null;
string artwork="";
app.MapPost("/state", async Task<IResult> () => {
    var session=Spotify();
    if (session is null) return Results.Json(new { state="empty" });
    var props=await session.TryGetMediaPropertiesAsync();
    if (props is null || string.IsNullOrWhiteSpace(props.Title)) return Results.Json(new { state="empty" });
    var key=props.Title+"\n"+props.Artist+"\n"+props.AlbumTitle;
    if (key!=artKey) {
        artwork=await Cover(props.Thumbnail);
        artKey=key;
    }
    var status=session.GetPlaybackInfo();
    var playing=status.PlaybackStatus==GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
    var time=session.GetTimelineProperties();
    var duration=Math.Max(0,time.EndTime.TotalSeconds);
    var pos=time.Position.TotalSeconds;
    if (playing && time.LastUpdatedTime.Year>2000)
        pos+=Math.Max(0,(DateTimeOffset.UtcNow-time.LastUpdatedTime).TotalSeconds);
    return Results.Json(new {
        state="ready",title=props.Title, artist=props.Artist, album=props.AlbumTitle, artwork,
        playing, duration, position=Math.Clamp(pos,0,duration), volume=Volume(null), battery=-1,
        canSeek=status.Controls.IsPlaybackPositionEnabled && duration>0
    });
});

app.MapPost("/{action}", async Task<IResult> (string action,HttpRequest request) => {
    if (action=="open") {
        Process.Start(new ProcessStartInfo("spotify:"){UseShellExecute=true});
        return Results.NoContent();
    }
    var session=Spotify();
    if (session is null) return Results.Conflict();
    if (!double.TryParse(request.Headers["X-Value"],CultureInfo.InvariantCulture,out var value)) value=-1;
    var ok=action switch {
        "toggle" => await session.TryTogglePlayPauseAsync(),
        "previous" => await session.TrySkipPreviousAsync(),
        "next" => await session.TrySkipNextAsync(),
        "volume" when value>=0 && value<=100 => Volume((int)Math.Round(value))>=0,
        "seek" when value>=0 && value<=session.GetTimelineProperties().EndTime.TotalSeconds =>
            await session.TryChangePlaybackPositionAsync(TimeSpan.FromSeconds(value).Ticks),
        _=>false
    };
    return ok ? Results.NoContent() : Results.Conflict();
});

app.Lifetime.ApplicationStarted.Register(() => {
    Console.WriteLine("Clickwheel is running. Keep this window open. Press Ctrl+C to stop.");
    var url = origin+"/#"+token;
    try { Process.Start(new ProcessStartInfo(url){UseShellExecute=true}); }
    catch { Console.WriteLine("Open this private address in your browser: "+url); }
});
await app.RunAsync();

static async Task<string> Cover(IRandomAccessStreamReference? thumbnail) {
    if (thumbnail is null) return "";
    try {
        using var stream=await thumbnail.OpenReadAsync();
        if (stream.Size>2_000_000 || stream.Size<4) return "";
        using var reader=new DataReader(stream);
        var size=await reader.LoadAsync((uint)stream.Size);
        var data=new byte[size];
        reader.ReadBytes(data);
        var kind=data[0]==0x89 ? "png" : "jpeg";
        return $"data:image/{kind};base64,"+Convert.ToBase64String(data);
    } catch { return ""; }
}

// Use only Spotify's app volume on the default output, never master volume.
static int Volume(int? requested) {
    var result=-1;
    try {
        using var enumerator=new MMDeviceEnumerator();
        using var output=enumerator.GetDefaultAudioEndpoint(DataFlow.Render,Role.Multimedia);
        var sessions=output.AudioSessionManager.Sessions;
        for (int i=0;i<sessions.Count;i++) {
            using var session=sessions[i];
            try {
                using var process=Process.GetProcessById((int)session.GetProcessID);
                if (!process.ProcessName.Equals("Spotify",StringComparison.OrdinalIgnoreCase)) continue;
                var volume=session.SimpleAudioVolume;
                if (requested.HasValue) volume.Volume=requested.Value/100f;
                result=(int)Math.Round(volume.Volume*100);
            } catch (ArgumentException) { /* Session ended between reads. */ }
        }
    } catch (Exception) { /* No active audio output. Keep the player usable. */ }
    return result;
}
