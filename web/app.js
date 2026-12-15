'use strict';
const $ = id => document.getElementById(id);
const wheel=$('wheel'), bar=$('bar'), menu=$('menu'), player=$('player');
const clamp=(n,max=1)=> Math.min(max,Math.max(0,n));
const time=n=>Math.floor(n/60)+':'+String(Math.floor(n%60)).padStart(2,'0');
let state={}, measured=performance.now(), mode='volume', preview=null, drag=null, modeTimer;
let volume=null, volumeTimer, refreshTimer, currentItem=0, prompt, errorTimer;
const choices=[...menu.children];

// The native launcher puts a random per-run key in the fragment. Never put
// it in an HTTP URL, link, analytics event or application log.
function pair(){
  if(!location.hash) return;
  localStorage.setItem('clickwheel-session',location.hash.slice(1));
  history.replaceState(null,'','/');
}
pair();
window.addEventListener('hashchange',()=>{pair(); refresh()});
async function request(action,value){
  const headers={'X-Clickwheel':localStorage.getItem('clickwheel-session')||''};
  if(value!=null) headers['X-Value']=String(value);
  const response=await fetch('/'+action,{method:'POST',headers,cache:'no-store',signal:AbortSignal.timeout(4500)});
  if(!response.ok) throw new Error(String(response.status));
  if(action==='state') return response.json();
}
async function send(action,value){
  try{await request(action,value);setTimeout(refresh,220)}
  catch{notice('Control unavailable')}
}
function notice(text){
  clearTimeout(errorTimer);
  $('heading').textContent=text;
  errorTimer=setTimeout(()=>{errorTimer=null;paint()},1900);
}
let busy=false;
async function refresh(){
  if(busy) return;
  busy=true;
  clearTimeout(refreshTimer);
  try {
    const next=await request('state');
    if(next.title!==state.title || next.artist!==state.artist || next.duration!==state.duration){
      mode='volume'; preview=null; volume=null; drag=null; $('thumb').hidden=true;
    }
    state=next;
    measured=performance.now();
  }catch(e){state={state:e.message==='403'?'unpaired':'offline'}}
  busy=false;
  paint();
  refreshTimer=setTimeout(refresh,document.hidden?8000:1600);
}
const position=()=>clamp((state.position||0)+(state.playing?(performance.now()-measured)/1000:0),state.duration||0);
function paint(){
  const ready=state.state==='ready', seeking=mode==='seek', loud=volume!=null;
  const now=preview??position(), ratio=loud?volume/100:now/(state.duration||1);
  $('song').hidden=!ready; $('empty').hidden=ready;
  if(!errorTimer) $('heading').textContent=!menu.hidden?'Menu':!ready?'Spotify':loud?'Volume':seeking||preview!=null?'Seeking':state.playing?'Now Playing':'Paused';
  $('symbol').textContent=ready?(state.playing?'▶':'Ⅱ'):'♫';
  $('power').textContent=state.battery>=0?state.battery+'%':'';
  $('ring').style.setProperty('--p',clamp(ratio)*100+'%');
  $('value').textContent=!ready?'':loud?Math.round(volume)+'%':seeking?time(now):'';
  $('mode').textContent=!ready?'':loud?'Volume':seeking?'Seek':'';
  if(!ready){
    const messages={
      offline:['Clickwheel is offline','Start Clickwheel on this computer'],
      unpaired:['Reconnect Clickwheel','Reopen from the desktop launcher'],
      denied:['Allow Spotify control','Check macOS Automation settings'],
      empty:['Choose a song','Play a track in Spotify Desktop'],
      closed:['Spotify is closed','Click to open Spotify']
    };
    const [title,note]=messages[state.state]||['Connecting…','Checking Spotify Desktop'];
    $('empty').firstElementChild.textContent=title;
    $('empty').lastElementChild.textContent=note;
    return;
  }
  for(const key of ['title','artist','album']){
    const text=state[key]||'';
    if($(key).textContent!==text) $(key).textContent=$(key).title=text;
  }
  const image=$('cover');
  if(state.artwork!==image.getAttribute('src')){
    image.hidden=true;
    if(state.artwork) image.src=state.artwork; else image.removeAttribute('src');
  }
  $('elapsed').textContent=loud?'Volume':time(now);
  $('remaining').textContent=loud?Math.round(volume)+'%':'−'+time(Math.ceil(Math.max(0,state.duration-now)));
  bar.disabled=!state.duration||state.canSeek===false;
  bar.value=Math.round(clamp(ratio)*1000);
  bar.style.setProperty('--p',clamp(ratio)*100+'%');
  bar.classList.toggle('seeking',seeking||preview!=null);
}
$('cover').onload=()=>{$('cover').hidden=false};
function returnLater(){
  clearTimeout(modeTimer);
  if(mode==='seek') modeTimer=setTimeout(()=>{mode='volume';paint()},6000);
}
function toggleMode(){
  if(state.state!=='ready') return refresh();
  if(!state.duration||state.canSeek===false) return notice('Seek unavailable');
  mode=mode==='volume'?'seek':'volume';volume=null;returnLater();paint();
}
function commit(){
  if(preview!=null){
    state.position=preview;measured=performance.now();preview=null;send('seek',state.position);
  }
  returnLater();paint();
}
function changeVolume(value){
  if(state.volume<0) return notice('Volume unavailable');
  volume=clamp(value,100);
  clearTimeout(volumeTimer);
  volumeTimer=setTimeout(()=>{if(!drag){volume=null;paint()}},1300);
  paint();
}
function saveVolume(){
  if(volume==null) return;
  changeVolume(volume);state.volume=Math.round(volume);
  send('volume',state.volume);
}
function showMenu(open){
  menu.hidden=!open;currentItem=0;
  choices.forEach((item,i)=>item.classList.toggle('selected',i===0));
  if(open){mode='volume';volume=null}
  paint();
}
function select(index){
  currentItem=clamp(index,choices.length-1);
  choices.forEach((item,i)=>item.classList.toggle('selected',i===currentItem));
}
function action(key){
  if(key==='top') {
    if(mode==='seek'){mode='volume';paint()}else showMenu(menu.hidden);
  }else if(key==='center') {
    if(!menu.hidden) choices[currentItem].click();else toggleMode();
  }else if(state.state==='ready') send({left:'previous',right:'next',bottom:'toggle'}[key]);
  else $('empty').click();
}
function point(event){
  const r=wheel.getBoundingClientRect();
  const x=(event.clientX-r.left)/r.width-.5,y=(event.clientY-r.top)/r.height-.5;
  return {angle:Math.atan2(y,x),radius:Math.hypot(x,y)};
}
wheel.onpointerdown=e=>{
  if(e.button!==0||drag) return;
  const {angle,radius}=point(e);
  if(radius>.51)return;
  const key=radius<.19?'center':['right','bottom','left','top'][(Math.round(angle*2/Math.PI)+4)%4];
  drag={key,angle,arc:0,active:false,id:e.pointerId};
  wheel.setPointerCapture(e.pointerId);
  clearTimeout(modeTimer);
};
wheel.onpointermove=e=>{
  if(!drag||drag.id!==e.pointerId||drag.key==='center')return;
  const {angle,radius}=point(e);
  if(radius<.17){drag.angle=null;return}
  const delta=drag.angle==null?0:angle-drag.angle;
  drag.angle=angle;
  drag.arc+=Math.atan2(Math.sin(delta),Math.cos(delta));
  if(!drag.active&&Math.abs(drag.arc)<.06)return;
  drag.active=true;
  $('thumb').hidden=false;
  $('thumb').style.transform='rotate('+(angle+Math.PI/2)+'rad)';
  if(!menu.hidden){
    if(Math.abs(drag.arc)<.45)return;
    select(currentItem+Math.sign(drag.arc));
  }else if(state.state==='ready'){
    const turns=drag.arc/(2*Math.PI);
    if(mode==='seek')preview=clamp((preview??position())+turns*Math.min(state.duration,240),state.duration);
    else changeVolume((volume??state.volume)+turns*60);
  }
  drag.arc=0;paint();
};
wheel.onpointerup=e=>{
  if(!drag||drag.id!==e.pointerId)return;
  const {active,key}=drag;
  $('thumb').hidden=true;drag=null;
  if(!active)action(key);
  else if(!menu.hidden)return;
  else if(mode==='seek')commit();
  else saveVolume();
  returnLater();
};
wheel.onpointercancel=()=>{drag=null;preview=null;volume=null;$('thumb').hidden=true;returnLater();paint()};
for(const button of wheel.querySelectorAll('button'))button.onclick=e=>{if(e.detail===0)action(button.id)};
let scrollTimer;
player.addEventListener('wheel',e=>{
  e.preventDefault();
  if(drag||!e.deltaY)return;
  if(!menu.hidden){select(currentItem+Math.sign(e.deltaY));return}
  if(state.state!=='ready')return;
  const delta=-Math.sign(e.deltaY)*Math.min(4,Math.abs(e.deltaY)/12);
  clearTimeout(scrollTimer);
  if(mode==='seek'){
    preview=clamp((preview??position())+delta,state.duration);
    scrollTimer=setTimeout(commit,180);returnLater();paint();
  }else{changeVolume((volume??state.volume)+delta);scrollTimer=setTimeout(saveVolume,130)}
},{passive:false});
bar.oninput=()=>{clearTimeout(modeTimer);volume=null;preview=bar.value/1000*state.duration;paint()};
bar.onchange=commit;
bar.onpointercancel=()=>{preview=null;returnLater();paint()};
function compact(){
  player.classList.toggle('compact');
  $('mini').textContent=player.classList.contains('compact')?'Full view':'Compact view';
  showMenu(false);
}
let tap;
$('song').onclick=e=>{
  if(!player.classList.contains('compact')||e.target===bar)return;
  clearTimeout(tap);
  if(e.detail===1)tap=setTimeout(()=>send('toggle'),420);
};
$('lcd').ondblclick=e=>{clearTimeout(tap);if(menu.hidden&&e.target!==bar)compact()};
$('lcd').oncontextmenu=e=>{e.preventDefault();showMenu(menu.hidden)};
$('empty').onclick=()=>['empty','closed'].includes(state.state)?send('open'):refresh();
$('mini').onclick=compact;
$('back').onclick=()=>showMenu(false);
$('launch').onclick=()=>{send('open');showMenu(false)};
function finish(dark){
  player.classList.toggle('dark',dark);
  $('graphite').setAttribute('aria-pressed',dark);
  $('silver').setAttribute('aria-pressed',!dark);
  $('finish').textContent=dark?'Silver finish':'Graphite finish';
  localStorage.setItem('clickwheel-color',dark?'dark':'light');
}
$('graphite').onclick=()=>finish(true);
$('silver').onclick=()=>finish(false);
$('finish').onclick=()=>{finish(!player.classList.contains('dark'));showMenu(false)};
const dialog=document.querySelector('dialog');
function instructions(title,lines){
  document.querySelector('h2').textContent=title;
  $('details').replaceChildren(...lines.map(text=>{const p=document.createElement('p');p.textContent=text;return p}));
  dialog.showModal();
}
$('help').onclick=$('guide').onclick=()=>{
  showMenu(false);
  instructions('Using Clickwheel',[
    'Sign in to Spotify Desktop and start a song. Keep the Clickwheel launcher running on this computer.',
    'Drag around the wheel to change volume. Press the center to seek, then turn and release. Press MENU to go back.',
    'Press the bottom to play or pause and the sides to skip. Double-click the screen for compact view. Right-click for the menu.',
    'Use Space to play or pause, the arrow keys to skip, and M for the menu.'
  ]);
};
$('close').onclick=()=>dialog.close();
window.addEventListener('beforeinstallprompt',e=>{e.preventDefault();prompt=e});
$('install').onclick=async()=>{
  if(prompt){await prompt.prompt();prompt=null;return}
  instructions('Install Clickwheel',[
    'In Chrome or Edge, use the browser menu to install this page as an app. In Safari on Mac, choose File → Add to Dock.',
    'The installed window still needs Clickwheel running locally. Use Open Web Player on Mac or the Windows launcher to reconnect after restarting Clickwheel.'
  ]);
};
window.onkeydown=e=>{
  if(dialog.open||e.ctrlKey||e.metaKey||e.altKey||e.target===bar)return;
  if(e.key===' '&&e.target.tagName==='BUTTON')return;
  const key={' ':'bottom',ArrowRight:'right',ArrowLeft:'left',m:'top',Escape:'top'}[e.key];
  if(key){e.preventDefault();action(key)}
};
document.onvisibilitychange=()=>{if(!document.hidden)refresh()};
finish(localStorage.getItem('clickwheel-color')==='dark');
setInterval(()=>{if(!document.hidden&&state.playing&&!drag)paint()},500);
refresh();
