const $=s=>document.querySelector(s), box=$('dialog'), details=$('#details');
let a=0,b=1,amount='1000',page='',rows=snapshot,timer;
const load=(k,d)=>{try{return JSON.parse(localStorage.getItem('flux.'+k))??d}catch{return d}};
const save=(k,v)=>{try{localStorage.setItem('flux.'+k,JSON.stringify(v))}catch{}};
let places=load('places',2),records=load('records',[]),motion=load('motion',true);
const dictionary={"选择原币种": ["元の通貨", "From"], "选择目标币种": ["換算先", "To"], "换算记录": ["換算履歴", "History"], "设置": ["設定", "Settings"], "汇率走势": ["レート推移", "Rate history"], "已复制": ["コピー済み", "Copied"], "复制换算结果": ["結果をコピー", "Copy result"], "已保存到换算记录": ["履歴に保存した", "Saved to history"], "退格": ["一文字消す", "Backspace"], "保存换算": ["履歴に保存", "Save conversion"], "清空": ["クリア", "Clear"], "点击键盘上的 ✓ 保存换算结果": ["キーパッドの ✓ で履歴に保存", "Tap ✓ to save a conversion"], "清空记录": ["履歴を消去", "Clear history"], "结果小数位数": ["小数点以下の桁数", "Decimal places"], "动态效果": ["アニメーション", "Motion"], "开启": ["オン", "On"], "关闭": ["オフ", "Off"], "一周": ["1週間", "1W"], "一月": ["1か月", "1M"], "三月": ["3か月", "3M"], "最高": ["高値", "High"], "最低": ["安値", "Low"], "交换币种": ["通貨を入れ替え", "Swap currencies"], "复制结果": ["結果をコピー", "Copy result"], "返回": ["戻る", "Back"], "对比币种": ["比較する通貨", "Compare currencies"], "添加": ["追加", "Add"], "移除": ["削除", "Remove"], "语言": ["言語", "Language"], "欧洲央行每日参考汇率": ["欧州中央銀行の参考レート", "ECB daily reference rates"], "内置数据": ["初期データ", "Bundled rates"], "本地缓存": ["保存済み", "Cached"], "已同步": ["更新済み", "Synced"], "仅供参考，实际汇率及手续费以银行报价为准。": ["参考値。実際のレートと手数料は銀行で確認。", "Indicative only. Bank rates and fees may differ."]};

let lang=load('lang',navigator.language.split('-')[0]);
if(!['zh','ja','en'].includes(lang))lang='en';
const t=k=>lang==='zh'?k:dictionary[k][lang==='ja'?0:1];
let display,synced=false;
function localize(){
 document.documentElement.lang=lang;
 document.title='Flux · '+({zh:'汇率换算',en:'Currency converter',ja:'通貨換算'})[lang];
 display=new Intl.DisplayNames([lang],{type:'currency'});
 for(const [selector,k] of Object.entries({'[data-open=history]':'换算记录','[data-open=settings]':'设置','#close':'返回','#more':'添加币种'}))
  $(selector).setAttribute('aria-label',t(k));
}
const currencyName=i=>lang==='zh'?names[i]:display.of(codes[i]);
Object.assign(dictionary,{'添加币种':['通貨を追加','Add currency'],'选择币种':['通貨を選択','Choose currency'],'输入金额':['金額を入力','Enter amount'],'拖动排序':['ドラッグで並べ替え','Drag to reorder']});
// Only the first visit needs a default. The device zone works even when
// the browser language differs from the country where the device is used.
function defaultPair(zone,language){
 // Region codes and IANA time zones (zone.tab), plus browser aliases.
 const locations={
  CNY:'CN PRC Asia/Shanghai Asia/Urumqi',
  JPY:'JP Japan Asia/Tokyo',
  HKD:'HK Hongkong Asia/Hong_Kong',
  GBP:'GB GG JE IM Europe/London Europe/Guernsey Europe/Isle_of_Man Europe/Jersey',
  KRW:'KR Asia/Seoul',
  AUD:'AU CX CC NF Australia/Lord_Howe Antarctica/Macquarie Australia/Hobart Australia/Melbourne Australia/Sydney Australia/Broken_Hill Australia/Brisbane Australia/Lindeman Australia/Adelaide Australia/Darwin Australia/Perth Australia/Eucla Indian/Cocos Indian/Christmas Pacific/Norfolk',
  CAD:'CA America/Montreal America/Yellowknife America/St_Johns America/Halifax America/Glace_Bay America/Moncton America/Goose_Bay America/Blanc-Sablon America/Toronto America/Iqaluit America/Atikokan America/Winnipeg America/Resolute America/Rankin_Inlet America/Regina America/Swift_Current America/Edmonton America/Cambridge_Bay America/Inuvik America/Vancouver America/Creston America/Dawson_Creek America/Fort_Nelson America/Whitehorse America/Dawson',
  SGD:'SG Asia/Singapore',
  THB:'TH Asia/Bangkok',
  NZD:'NZ CK NU TK NZ Pacific/Rarotonga Pacific/Niue Pacific/Auckland Pacific/Chatham Pacific/Fakaofo',
  CHF:'CH LI Europe/Zurich Europe/Vaduz',
  MYR:'MY Asia/Kuala_Lumpur Asia/Kuching',
  PHP:'PH Asia/Manila',
  INR:'IN Asia/Calcutta Asia/Kolkata',
  IDR:'ID Asia/Jakarta Asia/Pontianak Asia/Makassar Asia/Jayapura',
  DKK:'DK GL FO Europe/Copenhagen Atlantic/Faroe America/Nuuk America/Danmarkshavn America/Scoresbysund America/Thule',
  SEK:'SE Europe/Stockholm',
  NOK:'NO SJ Europe/Oslo Arctic/Longyearbyen',
  MXN:'MX America/Mexico_City America/Cancun America/Merida America/Monterrey America/Matamoros America/Chihuahua America/Ciudad_Juarez America/Ojinaga America/Mazatlan America/Bahia_Banderas America/Hermosillo America/Tijuana',
  BRL:'BR America/Noronha America/Belem America/Fortaleza America/Recife America/Araguaina America/Maceio America/Bahia America/Sao_Paulo America/Campo_Grande America/Cuiaba America/Santarem America/Porto_Velho America/Boa_Vista America/Manaus America/Eirunepe America/Rio_Branco',
  TRY:'TR Europe/Istanbul',
  ZAR:'ZA Africa/Johannesburg',
  EUR:'AT BE BG CY DE EE ES FI FR GR HR IE IT LT LU LV MT NL PT SI SK AD MC SM VA ME XK Europe/Andorra Europe/Vienna Europe/Brussels Europe/Sofia Asia/Nicosia Asia/Famagusta Europe/Berlin Europe/Busingen Europe/Tallinn Europe/Madrid Africa/Ceuta Atlantic/Canary Europe/Helsinki Europe/Paris Europe/Athens Europe/Zagreb Europe/Dublin Europe/Rome Europe/Vilnius Europe/Luxembourg Europe/Riga Europe/Monaco Europe/Podgorica Europe/Malta Europe/Amsterdam Europe/Lisbon Atlantic/Madeira Atlantic/Azores Europe/Ljubljana Europe/Bratislava Europe/San_Marino Europe/Vatican',
  USD:'US PR VI GU AS MP US/Eastern US/Pacific Pacific/Pago_Pago Pacific/Guam Pacific/Saipan America/Puerto_Rico America/New_York America/Detroit America/Kentucky/Louisville America/Kentucky/Monticello America/Indiana/Indianapolis America/Indiana/Vincennes America/Indiana/Winamac America/Indiana/Marengo America/Indiana/Petersburg America/Indiana/Vevay America/Chicago America/Indiana/Tell_City America/Indiana/Knox America/Menominee America/North_Dakota/Center America/North_Dakota/New_Salem America/North_Dakota/Beulah America/Denver America/Boise America/Phoenix America/Los_Angeles America/Anchorage America/Juneau America/Sitka America/Metlakatla America/Yakutat America/Nome America/Adak Pacific/Honolulu America/St_Thomas'
 };
 const find=key=>Object.keys(locations).find(code=>locations[code].split(' ').includes(key));
 let target=find(zone);
 if(!target){
  try{target=find(new Intl.Locale(language).maximize().region)}catch{}
 }
 // Avoid USD to USD, and keep the pair usable for unsupported locations.
 if(!target||target==='USD')target='EUR';
 return [codes.indexOf('USD'),codes.indexOf(target)];
}
const previous=load('cards',load('pair',null));
let list=previous??defaultPair(Intl.DateTimeFormat().resolvedOptions().timeZone,navigator.language);
a=previous?load('active',list[0]):list[0];b=load('target',null);
const cached=load('rates',null);
if(cached?.length>=20&&cached[0][0]>=snapshot[0][0])rows=cached;
const animate=()=>motion&&!matchMedia('(prefers-reduced-motion: reduce)').matches;
const cross=([,v])=>v[b]/v[a];
const format=(x,n)=>{while(x>0&&x*10**n<.5&&n<10)n++;return x.toLocaleString('en-US',{minimumFractionDigits:n,maximumFractionDigits:n})};
const input=()=>amount.replace(/^(\d+)/,s=>Number(s).toLocaleString('en-US'));
Object.assign(dictionary,{
 '走势日期':['レートの日付','Rate date'],'区间涨跌':['期間の変化','Period change'],
 '对比币种':['比較する通貨','Compare currencies']
});
const periods=[7,30,90];
let period=load('period',30);
if(!periods.includes(period))period=30;
const windowName=()=>period+({zh:'天',ja:'日',en:'D'})[lang];
const rateText=n=>format(n,Math.min(10,Math.max(2,5-Math.floor(Math.log10(n)))));
const pct=n=>(n>0?'+':'')+n.toFixed(2)+'%';
const dateLabel=(iso,full=false)=>new Intl.DateTimeFormat(lang,{timeZone:'UTC',year:full?'numeric':undefined,month:'short',day:'numeric'}).format(new Date(iso));
function series(){
 const cutoff=Date.parse(rows[0][0])-period*86400000;
 const points=rows.filter(r=>Date.parse(r[0])>=cutoff).reverse().map(r=>({date:r[0],time:Date.parse(r[0]),v:cross(r)}));
 const first=points[0],last=points.at(-1);
 const high=points.reduce((p,q)=>p.v>=q.v?p:q),low=points.reduce((p,q)=>p.v<=q.v?p:q);
 return {points,first,last,high,low,change:(last.v/first.v-1)*100};
}
function targets(parent){
 const options=list.filter(i=>i!==a);
 if(options.length===1){parent.replaceChildren();parent.hidden=true;return}
 parent.hidden=false;
 const key=[lang,a,b,...options].join('-');
 if(parent.dataset.key===key&&parent.childElementCount)return;
 parent.dataset.key=key;
 parent.innerHTML='<strong>'+codes[a]+' <span>→</span></strong><div class="chips"></div>';
 const rail=parent.lastChild;
 rail.setAttribute('role','group');rail.setAttribute('aria-label',t('对比币种'));
 for(const i of options){
  const btn=button(flags[i]+' '+codes[i],i===b?'chosen':'',()=>{
   if(b===i)return;
   b=i;remember();summary();
   if(box.open&&page==='chart')chart();
  },rail);
  btn.setAttribute('aria-pressed',i===b);
 }
 const selected=rail.querySelector('.chosen');
 rail.scrollLeft=selected.offsetLeft-(rail.clientWidth-selected.offsetWidth)/2;
}
function plot(svg,s,detail=false){
 const w=360,h=detail?182:80,pad=detail?12:5;
 svg.setAttribute('viewBox','0 0 '+w+' '+h);
 const {first,last,low,high,points}=s;
 const coords=points.map(p=>[pad+(w-2*pad)*(p.time-first.time)/(last.time-first.time||1),high.v===low.v?h/2:pad+(h-2*pad)*(high.v-p.v)/(high.v-low.v)]);
 const path='M'+coords.map(([x,y])=>x.toFixed(2)+','+y.toFixed(2)).join('L');
 const id=detail?'detailFill':'homeFill';
 const [x,y]=coords.at(-1);
 svg.innerHTML=`<defs><linearGradient id="${id}" x1="0" x2="0" y1="0" y2="1"><stop stop-color="#ff761a" stop-opacity=".3"/><stop offset="1" stop-color="#ff761a" stop-opacity="0"/></linearGradient></defs>
 <path d="${path} L${x} ${h} H${pad}Z" fill="url(#${id})" stroke="none"/>
 <path d="M${pad} ${coords[0][1]}H${w-pad}" stroke="#ffffff40" stroke-dasharray="3 5" stroke-width="1"/>
 <path d="${path}" stroke="#ff7626" fill="none" vector-effect="non-scaling-stroke" stroke-width="2.35" stroke-linejoin="round" stroke-linecap="round"/>
 ${detail?'<line id="guide" y1="0" y2="'+h+'" stroke="#ffffff70" stroke-dasharray="3 3"/>':''}
 <circle class="pin" cx="${x}" cy="${y}" r="${detail?5:3.5}" fill="#ff7626" stroke="#201e21" stroke-width="1.4"/>`;
 return coords;
}
let lastSummary;
function summary(){
 const multi=list.length>2;
 $('main').classList.toggle('multi',multi);
 targets($('#pairs'));
 const key=[a,b,period,lang,rows[0][0],rows.length].join('/');
 if(lastSummary===key&&summary.rows===rows)return;
 lastSummary=key;summary.rows=rows;
 const s=series();
 $('#rate').textContent='1 '+codes[a]+' = '+rateText(s.last.v)+' '+codes[b];
 $('#delta').textContent=windowName()+'  '+pct(s.change);
 $('#delta').className=s.change<0?'down':'up';
 $('#rangeStart').textContent=dateLabel(s.first.date);
 $('#rangeEnd').textContent=dateLabel(s.last.date);
 plot($('#spark'),s);
}
function chart(){
 const s=series();
 details.innerHTML='<div class="pairs" id="chartPairs"></div><div class="chartHead"><b></b><span></span></div><div id="quote"></div><div id="equivalent"></div><svg id="graph" viewBox="0 0 360 182" role="slider" tabindex="0"></svg><div class="dates"><span>'+dateLabel(s.first.date)+'</span><span>'+dateLabel(s.last.date)+'</span></div>';
 targets($('#chartPairs'));
 $('.chartHead b').textContent=codes[a]+' → '+codes[b];
 const badge=$('.chartHead span');
 badge.textContent=windowName()+'  '+pct(s.change);badge.className=s.change<0?'down':'up';
 const svg=$('#graph'),coords=plot(svg,s,true);
 let index=s.points.length-1;
 function select(n){
  index=Math.min(s.points.length-1,Math.max(0,n));
  const p=s.points[index],[x,y]=coords[index];
  $('#guide').setAttribute('x1',x);$('#guide').setAttribute('x2',x);
  const pin=svg.querySelector('circle');pin.setAttribute('cx',x);pin.setAttribute('cy',y);
  $('#quote').textContent='1 '+codes[a]+' = '+rateText(p.v)+' '+codes[b];
  $('#equivalent').textContent=value(a)+' '+codes[a]+' → '+format(Number(amount)*p.v,places)+' '+codes[b];
  $('#pointDate').textContent=dateLabel(p.date,true);
  svg.setAttribute('aria-valuenow',index);
  svg.setAttribute('aria-valuetext',$('#pointDate').textContent+' '+$('#quote').textContent);
 }
 $('#quote').insertAdjacentHTML('beforebegin','<div id="pointDate"></div>');
 svg.setAttribute('aria-label',t('走势日期'));svg.setAttribute('aria-valuemin',0);svg.setAttribute('aria-valuemax',index);
 select(index);
 function scrub(e){
  const rect=svg.getBoundingClientRect(),x=(e.clientX-rect.left)*360/rect.width;
  select(coords.reduce((best,c,i)=>Math.abs(c[0]-x)<Math.abs(coords[best][0]-x)?i:best,0));
 }
 svg.onpointerdown=e=>{svg.setPointerCapture(e.pointerId);scrub(e)};
 svg.onpointermove=e=>{if(svg.hasPointerCapture(e.pointerId)||e.pointerType==='mouse')scrub(e)};
 svg.onkeydown=e=>{
  const next={ArrowLeft:index-1,ArrowRight:index+1,Home:0,End:s.points.length-1}[e.key];
  if(next!==undefined){e.preventDefault();select(next)}
 };
 options(periods,periods.map(d=>d+({zh:'天',ja:'日',en:'D'})[lang]),period,d=>{period=d;save('period',d)});
 const stats=document.createElement('div');stats.className='stats';
 for(const [label,p] of [['最低',s.low],['最高',s.high]]){
  const btn=button('','',()=>select(s.points.indexOf(p)),stats);
  btn.innerHTML='<span>'+t(label)+' · '+dateLabel(p.date)+'</span><b>'+rateText(p.v)+'</b>';
 }
 details.append(stats);
 info();
}
const stack=$('#stack'),scroller=$('.cards');
let edit=-1,drag=null,converted=load('converted',false);
Object.assign(dictionary,{'输入金额后自动保存换算记录':['金額を入力すると履歴に自動保存','Conversions are saved after editing an amount']});
amount=load('lastAmount','1000');
if(load('converted',null)===null)converted=(amount.split('.')[1]?.length||0)>4;
function value(i){return i===a?(converted?format(+amount,places):input()):format(Number(amount)*rows[0][1][i]/rows[0][1][a],places)}
function removeCard(i){
 if(drag||list.length<2||!list.includes(i))return;
 const pos=list.indexOf(i);
 if(i===a)activate(list[pos+1]??list[pos-1]);
 list.splice(pos,1);
 paint(false);
 reveal(list[Math.min(pos,list.length-1)]);
}
function activate(i){
 if(i!==a){
  const n=Number(amount)*rows[0][1][i]/rows[0][1][a];
  amount=n.toFixed(12).replace(/\.?0+$/,'')||'0';b=a;a=i;converted=true;
 }
 paint(false);reveal(i);
}
function reveal(i){
 const el=stack.querySelector('[data-id="'+i+'"]');
 if(!el)return;
 const r=el.getBoundingClientRect(),s=scroller.getBoundingClientRect();
 if(r.bottom>s.bottom)scroller.scrollTop+=r.bottom-s.bottom;
 else if(r.top<s.top)scroller.scrollTop+=r.top-s.top;
}
function remember(){save('cards',list);save('target',b??null);save('active',a);save('lastAmount',amount);save('converted',converted)}
function paint(effect=true){
 if(drag)return;
 if(!list.includes(a))a=list[0];
 if(!list.includes(b)||a===b)b=list.find(i=>i!==a);
 remember();
 document.body.classList.toggle('off',!motion);
 $('main').classList.toggle('single',list.length===1);
 $('#trends').hidden=list.length===1;
 $('#more').hidden=list.length===codes.length;
 $('#more span').textContent=t('添加币种');

 for(const el of [...stack.children])if(!list.includes(+el.dataset.id))el.remove();
 list.forEach((i,j)=>{
  let el=stack.querySelector('[data-id="'+i+'"]');
  if(!el){
   el=document.createElement('article');el.dataset.id=i;
   el.innerHTML=art(codes[i])+'<button class="currency"><span class="flag">'+flags[i]+'</span>'+codes[i]+'</button><button class="delete"><svg viewBox="0 0 24 24"><path d="M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7"/></svg></button><button class="copy"><svg viewBox="0 0 24 24"><rect x="8" y="8" width="13" height="13" rx="2"/><path d="M5 16H3V3H16V5"/></svg></button><div class="amount"><small>'+symbols[i]+'</small><input type="text" inputmode="decimal" enterkeyhint="done" autocomplete="off" spellcheck="false" placeholder="0"><span aria-hidden="true"></span></div>';
   el.tabIndex=0;
   el.setAttribute('aria-label',codes[i]);
   el.onclick=e=>{
    if(drag||e.target.closest('input,button'))return;
    activate(i);
   };
   el.onkeydown=e=>{
    if(e.target!==el||drag||!['Enter',' '].includes(e.key))return;
    e.preventDefault();activate(i);
   };
   bindAmount(el.querySelector('input'),i);
   el.querySelector('.currency').onclick=()=>{edit=i;show('change')};
   el.querySelector('.delete').onclick=()=>removeCard(i);
   el.querySelector('.copy').onclick=async()=>{const v=value(i).replaceAll(',','');try{await navigator.clipboard.writeText(v);toast(t('已复制'))}catch{prompt(t('复制换算结果'),v)}};
   el.onpointerdown=e=>arm(e,el,i);
   el.setAttribute('aria-keyshortcuts','Alt+ArrowUp Alt+ArrowDown');
   el.addEventListener('keydown',e=>{
    if(e.target!==el||!e.altKey||drag||!['ArrowUp','ArrowDown'].includes(e.key))return;
    e.preventDefault();const pos=list.indexOf(i),to=pos+(e.key==='ArrowUp'?-1:1);
    if(to>=0&&to<list.length){list.splice(to,0,...list.splice(pos,1));paint(false);el.focus();reveal(i)}
   });
  }
  if(stack.children[j]!==el)stack.insertBefore(el,stack.children[j]||null);
  el.classList.toggle('active',i===a);
  el.setAttribute('aria-current',String(i===a));
  for(const [cl,k] of [['currency','选择币种'],['delete','移除'],['copy','复制结果'],['amount input','输入金额']])el.querySelector('.'+cl).setAttribute('aria-label',t(k)+' '+codes[i]);
  const btn=el.querySelector('.amount'),num=btn.querySelector('input'),measure=btn.lastChild;
  const v=value(i),changed=document.activeElement!==num&&num.value!==v;
  if(changed)num.value=v;
  measure.textContent=num.value||'0';
  const h=Math.min(65,btn.clientHeight*.94);
  btn.style.fontSize=h+'px';
  const width=measure.offsetWidth+btn.firstChild.offsetWidth+8;
  if(width>btn.clientWidth)btn.style.fontSize=Math.max(16,h*(btn.clientWidth-12)/(width-8))+'px';
  num.style.width=Math.ceil(measure.getBoundingClientRect().width+3)+'px';
  el.classList.toggle('long',width>btn.clientWidth*.72);
  if(changed&&effect&&animate())num.animate([{opacity:.6,transform:'translateY(3px)'},{opacity:1,transform:'none'}],{duration:135});
 });
 if(list.length>1)summary();
}
let holding=null,ignoreClick=false;
function clearHold(){
 if(holding)clearTimeout(holding.timer);
 holding=null;
}
function arm(e,el,i){
 if(drag||!e.isPrimary||e.button!==0)return;
 clearHold();ignoreClick=false;
 if(list.length<2||e.target.closest('button,input'))return;
 const id=e.pointerId,x=e.clientX,y=e.clientY;
 holding={id,x,y,timer:setTimeout(()=>{
  holding=null;
  if(!el.isConnected||!list.includes(i))return;
  try{el.setPointerCapture(id)}catch{return}
  ignoreClick=true;
  drag={id,el,i,y,initial:y,offset:y-el.getBoundingClientRect().top,old:list.slice()};
  document.body.classList.add('sorting');el.classList.add('dragging');
  drag.frame=requestAnimationFrame(move);
 },360)};
}
stack.addEventListener('touchmove',e=>{
 if(drag&&e.cancelable)e.preventDefault();
},{passive:false});
stack.addEventListener('touchstart',e=>{
 if(e.touches.length>1)cancelSort();
},{passive:true});
stack.addEventListener('contextmenu',e=>{
 if(!e.target.closest('button,input'))e.preventDefault();
});
stack.addEventListener('click',e=>{
 if(ignoreClick&&e.detail){ignoreClick=false;e.preventDefault();e.stopPropagation()}
},true);
function cancelSort(){
 clearHold();
 if(drag)finish({pointerId:drag.id,type:'pointercancel'});
}
window.addEventListener('blur',cancelSort);
window.addEventListener('keydown',e=>{if(e.key==='Escape')cancelSort()});
function move(){
 if(!drag)return;
 const {el,y,offset,i}=drag,s=scroller.getBoundingClientRect();
 if(Math.abs(y-drag.initial)>5&&y<s.top+35)scroller.scrollTop-=8;
 if(Math.abs(y-drag.initial)>5&&y>s.bottom-35)scroller.scrollTop+=8;
 const top=y-offset,step=el.offsetHeight+parseFloat(getComputedStyle(stack).gap);
 const to=Math.max(0,Math.min(list.length-1,Math.round((top-stack.getBoundingClientRect().top)/step)));
 if(list.indexOf(i)!==to){
  list.splice(to,0,...list.splice(list.indexOf(i),1));
  for(const child of stack.children)child.style.order=list.indexOf(+child.dataset.id);
 }
 el.style.transform='none';
 el.style.transform='translateY('+(top-el.getBoundingClientRect().top)+'px)';
 drag.frame=requestAnimationFrame(move);
}
window.addEventListener('pointermove',e=>{
 if(holding?.id===e.pointerId&&Math.hypot(e.clientX-holding.x,e.clientY-holding.y)>8){
  clearHold();ignoreClick=true;
 }
 if(drag?.id===e.pointerId)drag.y=e.clientY;
});
function finish(e){
 if(holding?.id===e.pointerId)clearHold();
 if(!drag||e.pointerId!==drag.id)return;
 cancelAnimationFrame(drag.frame);
 if(e.type==='pointercancel')list=drag.old;
 else{drag.y=e.clientY;move();cancelAnimationFrame(drag.frame)}
 const {el,i}=drag;drag=null;
 el.style.transform='';el.classList.remove('dragging');document.body.classList.remove('sorting');
 for(const child of stack.children)child.style.order='';
 paint(false);reveal(i);
}
for(const event of ['pointerup','pointercancel'])window.addEventListener(event,finish,true);
function toast(t){clearTimeout(timer);$('#toast').textContent=t;$('#toast').style.opacity=1;timer=setTimeout(()=>$('#toast').style.opacity=0,1400)}
function bindAmount(field,i){
 let dirty=false;
 field.onfocus=()=>{
  dirty=false;
  activate(i);
  field.value=value(i).replaceAll(',','');
  paint(false);
  field.select();
  requestAnimationFrame(()=>{if(document.activeElement===field&&!dirty)field.select()});
 };
 field.oninput=e=>{
  if(e.isComposing)return;
  let v=field.value.normalize('NFKC').replace(/[\s'’]/g,'');
  if(v.includes(',')&&v.includes('.')){
   v=v.lastIndexOf(',')>v.lastIndexOf('.')?v.replaceAll('.','').replace(',','.'):v.replaceAll(',','');
  }else if(e.inputType==='insertFromPaste'&&/^\d{1,3}(,\d{3})+$/.test(v))v=v.replaceAll(',','');
  else v=v.replace(',','.');
  v=v.replace(/[^0-9.]/g,'');
  let [whole,...frac]=v.split('.');
  v=whole.slice(0,12)+(frac.length?'.'+frac.join('').slice(0,8):'');
  if(v!==field.value)field.value=v;
  dirty=true;converted=false;
  amount=v===''||v==='.'?'0':v.replace(/^\./,'0.').replace(/^0+(?=\d)/,'');
  paint();
 };
 field.oncompositionend=()=>field.oninput({});
 field.onkeydown=e=>{
  if(!e.isComposing&&(e.key==='Enter'||e.key==='Escape')){e.preventDefault();field.blur()}
 };
 field.onblur=()=>{
  if(dirty){
   amount=amount.replace(/\.$/,'');
   const entry=[a,...list.filter(j=>j!==a)].map(j=>value(j)+' '+codes[j]).join('  ·  ');
   if(list.length>1&&records[0]!==entry){records.unshift(entry);records=records.slice(0,40);save('records',records)}
  }
  dirty=false;paint(false);
 };
}
document.addEventListener('pointerdown',e=>{
 const field=document.activeElement;
 if(field?.matches('.amount input')&&field!==e.target)field.blur();
},true);
function button(label,cl,fn,parent=details){
 const btn=document.createElement('button');btn.className=cl;btn.textContent=label;btn.onclick=fn;parent.append(btn);return btn;
}
function options(values,labels,current,fn){
 const group=document.createElement('div');group.className='options';details.append(group);
 values.forEach((v,i)=>button(labels[i],v===current?'on':'',()=>{fn(v);paint();show(page)},group));
}
function info(){
 const status=rows===snapshot?'内置数据':synced?'已同步':'本地缓存';
 details.insertAdjacentHTML('beforeend','<div class="info"><b>'+t('欧洲央行每日参考汇率')+'</b><br>'+rows[0][0]+' · '+t(status)+' · Frankfurter<br>'+t('仅供参考，实际汇率及手续费以银行报价为准。')+'</div>');
}
function show(p){
 page=p;$('h2').textContent=({change:t('选择币种'),history:t('换算记录'),settings:t('设置'),more:t('添加币种'),chart:t('汇率走势')})[p];details.replaceChildren();
 if(p==='more'||p==='change'){
  const adding=p==='more';
  if(!adding&&list.length>1)button('−  '+t('移除')+' '+codes[edit],'row remove',()=>{
   box.close();removeCard(edit);
  });
  codes.forEach((code,i)=>{
   if(list.includes(i)&&(adding||i!==edit))return;
   const btn=button('','row'+(!adding&&edit===i?' selected':''),()=>{
    if(adding){list.push(i);if(list.length===2)b=i}
    else{
     list[list.indexOf(edit)]=i;
     if(a===edit){a=i}
     if(b===edit)b=i;
    }
    box.close();paint(false);
    if(adding)scroller.scrollTop=scroller.scrollHeight;
    else reveal(i);
   });
   btn.innerHTML='<span class="flag">'+flags[i]+'</span><b>'+code+'</b><span>'+currencyName(i)+'</span>';
  });
 }else if(p==='history'){
  if(!records.length)details.textContent=t('输入金额后自动保存换算记录');
  else{
   for(const entry of records){const el=document.createElement('div');el.className='entry';el.textContent=entry;details.append(el)}
   button(t('清空记录'),'accent',()=>{records=[];save('records',[]);show(p)});
  }
 }else if(p==='settings'){
  details.textContent=t('结果小数位数');
  options([0,2,4,6],[0,2,4,6],places,v=>{places=v;save('places',v)});
  button(t('动态效果')+'　'+(motion?t('开启'):t('关闭')),'row',()=>{motion=!motion;save('motion',motion);paint(false);show(p)});
  details.append(t('语言'));
  options(['zh','ja','en'],['中文','日本語','English'],lang,v=>{lang=v;save('lang',v);localize()});
  info();
 }else{
  chart();
 }
 if(!box.open)box.showModal();box.scrollTop=0;
 if(p==='chart'){const rail=$('#chartPairs .chips');if(rail)rail.scrollLeft=rail.querySelector('.chosen').offsetLeft-rail.clientWidth/2+40}
}
document.querySelectorAll('[data-open]').forEach(btn=>btn.onclick=()=>show(btn.dataset.open));
$('#close').onclick=()=>box.close();
localize();addEventListener('resize',()=>paint(false));paint(false);reveal(a);
async function update(){
 if(!navigator.onLine||Date.now()-load('checked',0)<3600000)return;
 try{
  const now=new Date(),start=new Date(now-100*86400000).toISOString().slice(0,10);
  const r=await fetch('https://api.frankfurter.dev/v1/'+start+'..',{credentials:'omit',referrerPolicy:'no-referrer'});
  if(!r.ok)return;
  const data=await r.json();if(data.base!=='EUR')return;
  const next=Object.keys(data.rates).filter(d=>/^\d{4}-\d\d-\d\d$/.test(d)).sort().reverse().map(d=>[d,codes.map(k=>k==='EUR'?1:data.rates[d][k])]).filter(([,v])=>v.every(n=>Number.isFinite(n)&&n>0));
  if(next.length>=20&&next[0][0]>=rows[0][0]){rows=next;synced=true;save('checked',Date.now());save('rates',rows);paint();if(box.open&&['chart','settings'].includes(page))show(page)}
 }catch{}
}
update();

addEventListener('online',update);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)update()});
if('serviceWorker' in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>{});
