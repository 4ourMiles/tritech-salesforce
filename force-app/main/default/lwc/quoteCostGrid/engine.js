/* Quote Cost Grid engine. Draws the grid into `root` (a lwc:dom="manual" element) and handles every
   key, click and paste. It never talks to Salesforce itself: `hooks.save(changes)` and `hooks.back()` do.
   The cost math mirrors QuoteLaborService and QLICreateControllerService so the screen and the saved lines agree. */
export function mountGrid(root, D, hooks, opts) {
opts=opts||{};
function $(id){return root.querySelector('#'+id);}
var offs=[];function onRoot(type,fn){root.addEventListener(type,fn);offs.push(function(){root.removeEventListener(type,fn);});}
var P={},PL=[];
D.products.forEach(function(p){P[p.id]={id:p.id,n:p.n,g:p.g,c:p.c,pick:p.pick,lab:p.lab?{rt:[p.rt],ot:[p.ot],dt:[p.dt]}:null};if(p.pick)PL.push(P[p.id]);});
var SCHED=Object.keys(D.rates);
var LABFAM=D.families.filter(function(f){return f.lab;}).map(function(f){return f.name;}),OTHFAM=D.families.filter(function(f){return !f.lab;}).map(function(f){return f.name;});
if(!LABFAM.length)LABFAM=['Labor'];if(!OTHFAM.length)OTHFAM=['Misc'];
var ALWAYS_OPEN=[LABFAM.indexOf('Labor')>=0?'Labor':LABFAM[0],'Equipment','Material'];
/* Labor and everything else get their own columns, as on the current screen */
var COLS={
 lab:[{k:'p',label:'Product',t:'pick',w:180},{k:'px',label:'Prefix',t:'text',w:80},{k:'d',label:'Description',t:'text'},
      {k:'t',label:'Type of Days',t:'pick',w:104},{k:'cr',label:'Multiplier',t:'num',w:80},{k:'he',label:'Hours',t:'num',w:64},
      {k:'q',label:'Total Hours',t:'num',calc:1,w:86},{k:'rt',label:'RT',t:'num',calc:1,w:56},{k:'ot',label:'OT',t:'num',calc:1,w:56},{k:'dt',label:'DT',t:'num',calc:1,w:56},
      {k:'c',label:'Cost / Hr',t:'money',calc:1,w:80},{k:'tc',label:'Total',t:'money',calc:1,w:96}],
 oth:[{k:'p',label:'Product',t:'pick',w:180},{k:'px',label:'Prefix',t:'text',w:80},{k:'d',label:'Description',t:'text'},
      {k:'q',label:'Qty',t:'num',w:90},{k:'c',label:'Unit Cost',t:'money',w:110},{k:'tc',label:'Total',t:'money',calc:1,w:120}]};
COLS.auto=COLS.oth;
var uid=1;
function mkRow(o){var r={id:uid++,sfId:null,fromHist:null,st:null,sec:'oth',fam:null,p:null,px:'',d:'',q:null,c:null,t:null,cr:null,he:null,auto:false,bad:null};for(var k in o)r[k]=o[k];return r;}
function fromSf(q){return q.rows.map(function(x){
  var lab=P[x.p]&&P[x.p].lab,cr=lab?(x.cr||1):null;
  return mkRow({sfId:x.id,p:x.p,px:x.px||'',d:x.d||'',q:x.q,c:lab?null:x.c,t:x.t||null,cr:cr,he:lab?(x.he!=null?x.he:x.q/cr):null,auto:!!x.auto,code:x.code,sec:lab?'lab':'oth',
    // what the line's breakdown lines hold in Salesforce, shown until its hours, multiplier, type of days or product change
    st:(lab&&x.kids)?{key:[x.p,x.t||null,cr,(x.he!=null?x.he:x.q/cr)].join('|'),sc:x.sc||0,rt:x.srt||0,ot:x.sot||0,dt:x.sdt||0}:null});});}
var S={sheets:D.quotes.map(function(q){var rows=fromSf(q);return{sfId:q.id,name:q.name,name0:q.name,primary:!!q.primary,primary0:!!q.primary,rows:rows,orig:JSON.stringify(rows),undo:[],redo:[]};}),si:0,sel:null,k:'p',edit:null,busy:false};
S.sheets.forEach(function(q,i){if(q.sfId===(opts.activeQuoteId||D.quoteId))S.si=i;});
if(opts.activeName)S.sheets.forEach(function(q,i){if(q.name===opts.activeName)S.si=i;});
var MAXQ=D.maxQuotes||6,gridFocus=false;
S.help=true;try{S.help=window.localStorage.getItem('quote-cost-grid-help')!=='0';}catch(x){}
root.classList.toggle('showhelp',S.help);
S.removed=[];      // Salesforce Ids of quotes taken out of the group, applied on Save
function sh(){return S.sheets[S.si];}
function isLab(r){return !!(r.p&&P[r.p]&&P[r.p].lab);}
function secOf(r){return r.auto?'auto':(r.p&&P[r.p]?(P[r.p].lab?'lab':'oth'):r.sec);}
function pname(r){return r.p?(P[r.p]?P[r.p].n:(r.pn||'')):'';}
function dirty(){return S.removed.length>0||S.sheets.some(function(q){return q.renamed||!q.sfId||q.diffN||q.primary!==q.primary0;});}
function price(c,m){c=+c||0;m=+m||0;return m>0&&m<100?c/(1-m/100):c;}
function round2(x){return Math.round(x*100)/100;}
function byId(id){return sh().rows.filter(function(r){return r.id===id;})[0]||null;}

/* ---- the same math Salesforce uses ---- */
function asSaved(r){return !!(r.sfId&&r.st&&r.st.key===[r.p,r.t||null,r.cr,r.he].join('|'));}
function calc(r,laborCost){
  var o={h:{rt:0,ot:0,dt:0},tc:0,uc:null,tip:''};
  if(!r.p)return o;
  if(r.auto&&r.code==='Consumables'){
    // unchanged labor: show the consumables Salesforce holds. Changed labor: what they will be after saving.
    var s0=sh();o.uc=(r.sfId&&r.c!=null&&s0.labor0!=null&&Math.abs(laborCost-s0.labor0)<0.005)?+r.c:laborCost*D.consumablesPct/100;o.tc=o.uc;return o;}
  if(isLab(r)){
    var f=D.rates[r.t],L=P[r.p].lab,q=+r.q||0,tips=[];
    if(asSaved(r)){o.h={rt:r.st.rt,ot:r.st.ot,dt:r.st.dt};o.tc=r.st.sc;o.uc=q?o.tc/q:0;o.tip='As saved on the quote. Changing the hours, multiplier or type of days reprices this line at today\'s labor rates.';return o;}
    if(!f||!q)return o;
    [['rt','Regular time'],['ot','Overtime'],['dt','Double time']].forEach(function(k,i){
      if(!f[i])return;
      var h=f[i]*q,c=L[k[0]][0];
      if(c==null)return;
      o.h[k[0]]=h;o.tc+=h*c;tips.push(k[1]+': '+fmt(h,'num')+' h at $'+fmt(c,'money'));});
    o.uc=o.tc/q;o.tip='At today\'s labor rates. '+tips.join('; ');
    return o;
  }
  var q2=+r.q||0;o.uc=+r.c||0;o.tc=q2*o.uc;return o;
}
function compute(){
  var rows=sh().rows,labor=0,out={};
  rows.forEach(function(r){if(isLab(r)){var x=calc(r,0);out[r.id]=x;labor+=x.tc;}});
  if(sh().labor0===undefined)sh().labor0=labor;          // labor cost as loaded, to tell whether consumables still stand
  rows.forEach(function(r){if(!out[r.id])out[r.id]=calc(r,labor);});
  return out;
}
function ensureAuto(){
  var s=sh(),hasLab=s.rows.some(isLab),has=s.rows.some(function(r){return r.code==='Consumables';});
  if(hasLab&&!has)s.rows.push(mkRow({p:'consumables',pn:'Consumables',d:'Consumables',q:1,auto:true,code:'Consumables'}));
  if(!hasLab&&has)s.rows=s.rows.filter(function(r){return r.code!=='Consumables';});
}
function editable(r,col){
  if(col.calc)return false;
  if(!r||!r.p)return col.k==='p'||col.k==='px'||col.k==='d';
  return !r.auto;
}
function fmt(v,t){if(v==null||v==='')return '';if(t==='money')return (+v).toLocaleString('en-US',{minimumFractionDigits:2,maximumFractionDigits:2});if(t==='pct')return (+v).toFixed(2);if(t==='num')return String(round2(+v));return String(v);}
function esc(s){return String(s).replace(/[&<>"]/g,function(ch){return{'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[ch];});}

/* ---- what is on screen, in order: sections, family bands, rows, one add-row per section ---- */
function famOf(r){return r.p&&P[r.p]?P[r.p].g:r.fam;}
function layout(){
  var s0=sh(),rows=s0.rows,shut=s0.shut||(s0.shut={}),L={lab:[],oth:[],auto:[]},nav=[];
  function groups(sec,fams){
    var mine=rows.filter(function(r){return secOf(r)===sec;}),all=fams.slice();
    mine.forEach(function(r){var g=famOf(r)||fams[0];if(all.indexOf(g)<0)all.push(g);});
    return all.map(function(g){
      var rs=mine.filter(function(r){return (famOf(r)||fams[0])===g;});
      // closed or open as the user last left it; otherwise an empty group outside the main three starts closed
      return{name:g,sec:sec,rows:rs,shut:shut[g]!==undefined?!!shut[g]:(!rs.length&&ALWAYS_OPEN.indexOf(g)<0)};
    });
  }
  L.lab=groups('lab',LABFAM);L.oth=groups('oth',OTHFAM);
  L.auto=rows.filter(function(r){return r.auto;});
  L.lab.concat(L.oth).forEach(function(g){if(g.shut){nav.push('shut:'+g.sec+':'+g.name);return;}g.rows.forEach(function(r){nav.push(r.id);});nav.push('new:'+g.sec+':'+g.name);});
  L.nav=nav;return L;
}
function secOfSel(sel){if(typeof sel==='string')return sel.split(':')[1];var r=byId(sel);return r?secOf(r):'oth';}
function famOfSel(sel){if(typeof sel==='string')return sel.split(':').slice(2).join(':');var r=byId(sel);return r?famOf(r):null;}
function colsOfSel(sel){return COLS[secOfSel(sel)];}

/* ---- render ---- */
var grid=$('grid');
var ACT='<button type="button" tabindex="-1" data-act="dup" data-id="__ID__" title="Duplicate this line" aria-label="Duplicate this line"><svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><rect x="5" y="5" width="8.5" height="8.5" rx="1.5" fill="none" stroke="currentColor" stroke-width="1.4"/><path d="M3 10.5V3.8C3 3.1 3.6 2.5 4.3 2.5H10.5" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/></svg></button><button type="button" tabindex="-1" data-act="del" data-id="__ID__" title="Delete this line" aria-label="Delete this line"><svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><path d="M3 4.5h10M6.5 4.5V3h3v1.5M4.5 4.5l.6 8.5h5.8l.6-8.5M7 7v4M9 7v4" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg></button>';
function render(){
  ensureAuto();
  var s=sh(),X=compute(),L=layout(),n=0;
  if(S.sel==null||L.nav.indexOf(S.sel)<0)S.sel=L.nav[0];
  if(typeof S.sel==='string'||!colsOfSel(S.sel).some(function(c){return c.k===S.k;}))S.k='p';
  function cells(r,sec,selId){
    var x=r?X[r.id]:null,t='';
    COLS[sec].forEach(function(col){
      var ed=editable(r,col),v='',c=[],tip='',err='';
      if(col.c)c.push('c');else if(col.t!=='pick'&&col.t!=='text')c.push('n');
      if(col.k==='px')c.push('px');
      if(r){
        var k=col.k;
        if(k==='p'){v=r.bad?'<span class="bad">No match: '+esc(r.bad)+'</span>':esc(pname(r));if(r.bad)err='"'+r.bad+'" is not a product in this group. Pick one from the list.';else if(pname(r).length>28)tip=pname(r);}
        else if(k==='px')v=esc(r.px||'');
        else if(k==='d'){v=esc(r.d||'');if((r.d||'').length>30)tip=r.d;}
        else if(k==='t')v=esc(r.t||'');
        else if(k==='cr'||k==='he')v=fmt(r[k],'num');
        else if(k==='q')v=r.p||r.q!=null?fmt(r.q,'num'):'';
        else if(k==='rt'||k==='ot'||k==='dt'){v=r.p?fmt(x.h[k],'num'):'';if(r.p&&!x.h[k])c.push('zero');}
        else if(k==='c'){v=x&&x.uc!=null?fmt(x.uc,'money'):'';if(x&&x.tip)tip=x.tip;}
        else if(k==='tc')v=r.p?fmt(x.tc,'money'):'';
        if(r.p&&!r.auto){
          var why='';
          if(sec==='lab'){if(k==='he'&&!(+r.he))why='Enter the hours per person, greater than zero.';if(k==='cr'&&!(+r.cr))why='Enter the multiplier (crew size), 1 or more.';if(k==='t'&&!D.rates[r.t])why='Pick a Type of Days so the hours can be split into regular, overtime and double time.';}
          else{if(k==='q'&&!(+r.q))why='Enter a quantity.';if(k==='c'&&r.c==null)why='Enter a unit cost (0 is allowed).';}
          if(why){c.push('err');err=why;}
        }
        if(r.bad&&k==='p')c.push('err');
      }else if(col.k==='p')v='Add '+esc(String(selId).split(':').slice(2).join(':'))+'…';
      if(!ed)c.push('ro');
      var on=selId===S.sel&&col.k===S.k;if(on)c.push('act');
      if(!ed&&r&&!tip&&col.calc)tip='Calculated';
      t+='<td class="'+c.join(' ')+'" data-k="'+col.k+'"'+(tip?' title="'+esc(tip)+'"':'')+(err?' data-tip="'+esc(err)+'"':'')+(on?' id="qg-cell" aria-label="'+esc(col.label+': '+(String(v).replace(/<[^>]+>/g,'')||'empty')+(ed?'':', calculated')+(err?'. Needs fixing: '+err:''))+'"':'')+'>'+v+'</td>';
    });
    return t;
  }
  function tr(r,sec,selId){if(r)n++;return '<tr class="'+(selId===S.sel?'cur ':'')+(r?(r.auto?'auto':''):'blank')+'" data-sel="'+selId+'"><td class="rn">'+(r?n:'+')+'</td><td class="acts">'+(r?ACT.replace(/__ID__/g,r.id):'')+'</td>'+cells(r,sec,selId)+'</tr>';}
  function head(sec){return '<thead><tr><th></th><th class="acts"></th>'+COLS[sec].map(function(c){return '<th scope="col" class="'+(c.c?'c':(c.t==='pick'||c.t==='text'?'':'n'))+'"'+(c.w?' style="width:'+c.w+'px"':'')+'>'+c.label+'</th>';}).join('')+'</tr></thead>';}
  function band(g,sec){
    var tc=0,hrs=0;g.rows.forEach(function(r){var x=X[r.id];tc+=x.tc;hrs+=(+r.q||0);});
    var span=COLS[sec].length+1;
    var sel='shut:'+sec+':'+g.name,cur=g.shut&&sel===S.sel,count=g.rows.length?g.rows.length+' line'+(g.rows.length===1?'':'s')+(sec==='lab'?' · '+fmt(hrs,'num')+' hours':''):'none yet';
    return '<tr class="band'+(g.rows.length?'':' empty')+(g.shut?' shut':'')+(cur?' cur':'')+'" data-fam="'+esc(g.name)+'"'+(g.shut?' data-sel="'+sel+'"':'')+'>'
      +'<td colspan="'+span+'"'+(g.shut?' data-k="p"':'')+(cur?' class="act" id="qg-cell" aria-label="'+esc(g.name)+', closed, '+count+'. Press Enter to open and add a line."':'')+'>'
      +'<i data-toggle="1" role="button" aria-expanded="'+(g.shut?'false':'true')+'" aria-label="'+(g.shut?'Open ':'Close ')+esc(g.name)+'" title="'+(g.shut?'Open':'Close')+' this group">'+(g.shut?'▸':'▾')+'</i>'+esc(g.name)+'<span>'+count+'</span></td>'
      +'<td class="n">'+(g.rows.length?'$'+fmt(tc,'money'):'')+'</td></tr>';
  }
  function section(title,sub,sec,groups,total){
    n=0;var h='<section class="sec"><h2>'+title+'<span>'+sub+'</span><b>$'+fmt(total,'money')+'</b></h2><div class="scroll"><table class="'+(sec==='lab'?'lab':'oth')+'">'+head(sec)+'<tbody>';
    groups.forEach(function(g){h+=band(g,sec);if(g.shut)return;g.rows.forEach(function(r){h+=tr(r,sec,r.id);});h+=tr(null,sec,'new:'+sec+':'+g.name);});
    return h+'</tbody></table></div></section>';
  }
  var tot={lab:0,oth:0,auto:0,tc:0,hrs:0};
  s.rows.forEach(function(r){if(!r.p)return;var x=X[r.id],sec=secOf(r);tot[sec]+=x.tc;tot.tc+=x.tc;if(sec==='lab')tot.hrs+=(+r.q||0);});
  var html=section('Labor',fmt(tot.hrs,'num')+' hours','lab',L.lab,tot.lab)+section('Non Labor Costs','','oth',L.oth,tot.oth);
  if(L.auto.length){n=0;html+='<section class="sec"><h2>Calculated by Salesforce<span>Consumables follow labor cost. Use tax updates on save.</span><b>$'+fmt(tot.auto,'money')+'</b></h2><div class="scroll"><table class="oth">'+head('auto')+'<tbody>'+L.auto.map(function(r){n++;return '<tr class="auto"><td class="rn"></td><td class="acts"></td>'+cells(r,'auto',null)+'</tr>';}).join('')+'</tbody></table></div></section>';}
  grid.innerHTML=html;
  // only categories that carry a cost are listed
  var cat=function(k,v){return '<span><span class="k">'+esc(k)+'</span><span class="v">'+v+'</span></span>';};
  var th=tot.hrs?cat('Labor Hours',fmt(tot.hrs,'num')):'';
  L.lab.concat(L.oth).forEach(function(g){var c=0;g.rows.forEach(function(r){c+=X[r.id].tc;});if(c)th+=cat(g.name,'$'+fmt(c,'money'));});
  L.auto.forEach(function(r){var c=X[r.id].tc;if(c)th+=cat(r.code==='Use Tax'?'Use Tax':'Consumables','$'+fmt(c,'money'));});
  $('tot').innerHTML='<span class="big"><span class="k">Total Cost</span><span class="v">$'+fmt(tot.tc,'money')+'</span></span>'+th;
  $('qname').textContent=s.name;
  $('qsub').textContent=[D.acctName,D.oppName,D.recordTypeName].filter(Boolean).join(' · ');
  $('tabs').innerHTML=S.sheets.map(function(q,i){
    var on=i===S.si;
    return '<button type="button" data-s="'+i+'" class="'+(on?'on':'')+'" role="tab" aria-selected="'+(on?'true':'false')+'" title="'+esc(q.name)+(q.primary?' (primary quote, synced to the opportunity)':'')+'">'
      +(q.primary?'<b class="pri" aria-label="Primary quote">P</b>':'')+'<span class="nm">'+esc(q.name)+'</span>'
      +(on?'<span class="caret" data-menu="1" role="button" aria-label="Quote actions" title="Quote actions">▾</span>':'')+'</button>';
  }).join('')+(S.sheets.length<MAXQ?'<button type="button" data-s="new" class="add">+ Blank quote</button>':'')+'<span class="fill"></span><button type="button" data-s="help" class="helpbtn" aria-expanded="'+(S.help?'true':'false')+'" title="'+(S.help?'Hide':'Show')+' keyboard help">?</button>';
  // unsaved changes, compared row by row with what was loaded
  var o=JSON.parse(s.orig),om={},add=0,chg=0,del=0,seen={};
  o.forEach(function(r){om[r.id]=JSON.stringify(r);});
  s.rows.forEach(function(r){if(r.auto)return;seen[r.id]=1;if(!om[r.id])add++;else if(om[r.id]!==JSON.stringify(r))chg++;});
  o.forEach(function(r){if(!r.auto&&!seen[r.id])del++;});
  S.diff={add:add,chg:chg,del:del};s.diffN=add+chg+del;
  var bad=grid.querySelectorAll('td.err').length;
  var bits=[];
  if(add+chg+del)bits.push('<b>'+chg+'</b> changed · <b>'+add+'</b> added · <b>'+del+'</b> removed');
  if(!s.sfId)bits.push('new quote, not saved yet');
  if(s.renamed)bits.push('renamed');
  if(S.sheets.some(function(q){return q.primary!==q.primary0;}))bits.push('primary quote changed');
  if(S.removed.length)bits.push(S.removed.length+' quote'+(S.removed.length>1?'s':'')+' removed');
  $('status').innerHTML=(bits.length?bits.join(' · '):'No unsaved changes')+(bad?' · <span style="color:var(--bad)">'+bad+' cell'+(bad>1?'s':'')+' to fix</span>':'');
  $('b-undo').disabled=S.busy||!s.undo.length;$('b-redo').disabled=S.busy||!s.redo.length;$('save').disabled=S.busy||!dirty();
  floatPairs().forEach(function(f){$(f[0]).disabled=$(f[1]).disabled;});   // the floating bar mirrors the header buttons
  $('busy').className=S.busy?'on':'';
  if(grid.querySelector('#qg-cell'))grid.setAttribute('aria-activedescendant','qg-cell');else grid.removeAttribute('aria-activedescendant');
  var at=grid.querySelector('td.act[data-tip]');if(at&&!S.edit)showTip(at);else hideTip();
  var a=grid.querySelector('td.act');if(a&&a.scrollIntoView)a.scrollIntoView({block:'nearest',inline:'nearest'});
}

/* ---- the message for a cell that needs fixing: shown at once on hover, and while the cell is selected ---- */
var tipEl=document.createElement('div');tipEl.id='qgtip';tipEl.setAttribute('role','tooltip');root.appendChild(tipEl);
function showTip(td){tipEl.textContent=td.getAttribute('data-tip');tipEl.style.display='block';var b=td.getBoundingClientRect();tipEl.style.left=Math.max(8,b.left)+'px';tipEl.style.top=(b.bottom+4)+'px';}
function hideTip(){tipEl.style.display='none';}
grid.addEventListener('mouseover',function(ev){var td=ev.target.closest('td[data-tip]');if(td)showTip(td);});
grid.addEventListener('mouseout',function(ev){if(!ev.target.closest('td[data-tip]'))return;var at=grid.querySelector('td.act[data-tip]');if(at&&!S.edit)showTip(at);else hideTip();});

/* ---- changes ---- */
function snap(){var s=sh();s.undo.push(JSON.stringify(s.rows));if(s.undo.length>100)s.undo.shift();s.redo=[];}
function swap(from,to,word){
  var s=sh();if(!from.length)return;
  var before=s.rows;to.push(JSON.stringify(before));s.rows=JSON.parse(from.pop());
  var was={},now={},hit=[],gone=[];
  before.forEach(function(r){was[r.id]=JSON.stringify(r);});
  s.rows.forEach(function(r){now[r.id]=1;if(!r.auto&&was[r.id]!==JSON.stringify(r))hit.push(r);});
  before.forEach(function(r){if(!now[r.id]&&!r.auto)gone.push(r);});
  hit.concat(gone).forEach(function(r){var f=famOf(r);if(f&&s.shut)s.shut[f]=false;});   // open the group so the change can be seen
  if(hit.length)S.sel=hit[0].id;
  render();
  var trs=hit.map(function(r){return grid.querySelector('tr[data-sel="'+r.id+'"]');});
  gone.forEach(function(r){trs.push(grid.querySelector('tr.band[data-fam="'+famOf(r)+'"]'));});
  trs=trs.filter(Boolean);
  trs.forEach(function(t){t.classList.add('flash');});
  if(trs[0]&&trs[0].scrollIntoView)trs[0].scrollIntoView({block:'nearest'});
  setTimeout(function(){trs.forEach(function(t){t.classList.remove('flash');});},1600);
  var what=hit.length?(hit.length===1?'the highlighted line':hit.length+' highlighted lines')+(hit.length===1?' is':' are')+' back to how '+(hit.length===1?'it was':'they were')+(word==='Undo'?' before':' after')+' the change':'';
  if(gone.length)what+=(what?'; ':'')+(gone.length===1?'a line was removed from ':gone.length+' lines were removed from ')+(famOf(gone[0])||'the quote');
  if(gone.length)note(word+': '+what+'.');      // a changed line flashes; a removed one has nothing left to flash, so say it
}
function undo(){swap(sh().undo,sh().redo,'Undo');}
function redo(){swap(sh().redo,sh().undo,'Redo');}
function num(v){if(v==null)return null;v=String(v).replace(/[$,%\s]/g,'');if(v==='')return null;var n=parseFloat(v);return isNaN(n)?null:n;}
function listFor(sec){return PL.filter(function(p){return sec==='lab'?!!p.lab:!p.lab;});}
function findProduct(txt,sec,fam){var q=txt.trim().toLowerCase(),list=listFor(sec).filter(function(p){return p.g===fam;});if(!q)return null;
  var f=list.filter(function(p){return p.n.toLowerCase()===q;})[0];if(f)return f;
  var st=list.filter(function(p){return p.n.toLowerCase().indexOf(q)===0;});if(st.length===1)return st[0];
  var inc=list.filter(function(p){return p.n.toLowerCase().indexOf(q)>=0;});return inc.length===1?inc[0]:null;}
function setProduct(r,p){r.p=p.id;r.bad=null;
  if(p.lab){r.sec='lab';r.c=null;if(!r.cr)r.cr=1;if(!D.rates[r.t])r.t=D.rates["5 - 8's"]?"5 - 8's":(SCHED[0]||null);r.q=r.he!=null?round2(r.cr*r.he):null;}
  else{r.sec='oth';r.c=p.c;r.cr=null;r.he=null;r.t=null;if(r.q==null)r.q=1;}}
function apply(r,col,raw){
  var k=col.k;
  if(k==='p'){if(typeof raw!=='object'&&String(raw).trim()==='')return;var p=typeof raw==='object'?raw:findProduct(String(raw),secOf(r),famOf(r));if(p)setProduct(r,p);else r.bad=String(raw).trim();return;}
  if(k==='px'){r.px=String(raw).trim().toUpperCase();return;}
  if(k==='d'){r.d=String(raw);return;}
  if(!editable(r,col))return;
  if(k==='t'){var v=String(raw).trim().toLowerCase(),nz=function(x){return x.toLowerCase().replace(/[^a-z0-9]/g,'');},m=SCHED.filter(function(x){return x.toLowerCase()===v;})[0]||SCHED.filter(function(x){return nz(x)===nz(v);})[0];r.t=m||(v?String(raw).trim():null);return;}
  var n=num(raw);
  if(k==='cr'){r.cr=n;r.q=(r.cr&&r.he!=null)?round2(r.cr*r.he):null;}
  else if(k==='he'){r.he=n;r.q=(r.he!=null)?round2((r.cr||1)*r.he):null;}
  else if(k==='q')r.q=n;
  else if(k==='c')r.c=n;
}
function rowFor(sel){if(typeof sel!=='string')return byId(sel);var r=mkRow({sec:secOfSel(sel),fam:famOfSel(sel)});sh().rows.push(r);return r;}
function move(dr,dc){
  var L=layout(),i=L.nav.indexOf(S.sel);if(i<0)i=0;
  if(dr){i=Math.max(0,Math.min(L.nav.length-1,i+dr));S.sel=L.nav[i];if(!colsOfSel(S.sel).some(function(c){return c.k===S.k;}))S.k='p';}
  if(dc){var cols=colsOfSel(S.sel),ci=0;cols.forEach(function(c,j){if(c.k===S.k)ci=j;});ci=Math.max(0,Math.min(cols.length-1,ci+dc));S.k=cols[ci].k;}
  render();}
function tabMove(back){
  var L=layout(),cols=colsOfSel(S.sel),ci=0;cols.forEach(function(c,j){if(c.k===S.k)ci=j;});
  var blank=typeof S.sel==='string';
  if(!blank&&ci+(back?-1:1)>=0&&ci+(back?-1:1)<cols.length){S.k=cols[ci+(back?-1:1)].k;render();return true;}
  var i=L.nav.indexOf(S.sel)+(back?-1:1);
  if(i<0||i>=L.nav.length)return false;              // first or last cell: let the browser move focus out of the grid
  S.sel=L.nav[i];var nc=colsOfSel(S.sel);S.k=(back&&typeof S.sel!=='string')?nc[nc.length-1].k:'p';render();return true;
}
function curCol(){return colsOfSel(S.sel).filter(function(c){return c.k===S.k;})[0];}

/* ---- editing ---- */
var pick=$('pick');
function startEdit(seed,caret){
  if(typeof S.sel==='string'&&S.sel.indexOf('shut:')===0){var sx=sh();sx.shut=sx.shut||{};sx.shut[famOfSel(S.sel)]=false;S.sel='new:'+S.sel.slice(5);S.k='p';render();}
  var r=typeof S.sel==='string'?null:byId(S.sel),col=curCol();
  if(!col||!editable(r,col))return;
  if(!r&&col.k==='p'){
    // a group with a single product (Equipment, Material, Rental): add the line straight away and go to its description
    var fam0=famOfSel(S.sel),only=listFor(secOfSel(S.sel)).filter(function(p){return p.g===fam0;});
    if(only.length===1){snap();var nr=rowFor(S.sel);setProduct(nr,only[0]);S.sel=nr.id;S.k='d';render();startEdit(seed);return;}
  }
  var td=grid.querySelector('td.act');if(!td)return;
  var cur='';if(r){if(col.k==='p')cur=r.bad||pname(r);else cur=r[col.k]==null?'':r[col.k];}
  // Description is edited in a box that keeps the column's width and grows down as the text wraps
  var grow=col.k==='d'&&!!r,inp=document.createElement(grow?'textarea':'input');if(grow)inp.rows=1;else inp.type='text';inp.id='cell-editor';inp.autocomplete='off';inp.value=seed!=null?seed:cur;if(!r&&col.k==='p')inp.placeholder='Type to search '+famOfSel(S.sel)+', or pick below';
  td.textContent='';td.appendChild(inp);
  if(grow){td.classList.add('editing');var fit=function(){inp.style.height='auto';inp.style.height=inp.scrollHeight+'px';};inp.addEventListener('input',fit);fit();}
  inp.focus();
  // Opening a cell without typing: text cells (Description, Prefix) put the cursor at the end so part of the text can be
  // changed; numbers and lists select everything so the next keystroke replaces it.
  if(seed==null){if(col.k==='d'||col.k==='px'){var end=caret!=null&&caret>=0&&caret<=inp.value.length?caret:inp.value.length;try{inp.setSelectionRange(end,end);}catch(x){}}else inp.select();}
  S.edit={inp:inp,col:col,sec:secOfSel(S.sel),fam:famOfSel(S.sel),hi:0,opts:null,all:seed==null};
  if(col.t==='pick'){inp.addEventListener('input',function(){S.edit.all=false;S.edit.hi=0;showPick();});showPick();
    if(seed==null&&cur!==''){var at=-1;S.edit.opts.forEach(function(o,i){if(o.a===cur)at=i;});if(at>=0){S.edit.hi=at;showPick();}}}
}
function showPick(){
  var e=S.edit;if(!e)return;var q=e.all?'':e.inp.value.trim().toLowerCase(),opts;
  if(e.col.k==='p'){var words=q.split(/\s+/).filter(Boolean);opts=listFor(e.sec).filter(function(p){return p.g===e.fam&&words.every(function(w){return p.n.toLowerCase().indexOf(w)>=0;});}).sort(function(a,b){return (a.n.toLowerCase().indexOf(q)===0?0:1)-(b.n.toLowerCase().indexOf(q)===0?0:1);}).map(function(p){return{v:p,a:p.n,b:p.lab?'':'$'+fmt(p.c,'money')};});}
  else opts=SCHED.filter(function(s){return s.toLowerCase().indexOf(q)>=0;}).map(function(s){var f=D.rates[s];return{v:s,a:s,b:Math.round(f[0]*100)+'% RT · '+Math.round(f[1]*100)+'% OT · '+Math.round(f[2]*100)+'% DT'};});
  e.opts=opts;e.hi=Math.min(e.hi,Math.max(0,opts.length-1));
  pick.innerHTML=opts.length?opts.map(function(o,i){return '<div data-i="'+i+'" class="'+(i===e.hi?'hi':'')+'" role="option">'+esc(o.a)+'<span>'+esc(o.b)+'</span></div>';}).join(''):'<div class="none">No '+esc(e.col.k==='p'?e.fam+' product':'type of days')+' matches</div>';
  var b=e.inp.getBoundingClientRect();pick.style.display='block';pick.style.left=b.left+'px';pick.style.top=b.bottom+'px';
  var hi=pick.querySelector('.hi');if(hi&&hi.scrollIntoView)hi.scrollIntoView({block:'nearest'});
}
function endEdit(commit,dr,dc,chosen){
  var e=S.edit;if(!e)return;S.edit=null;pick.style.display='none';
  if(commit){
    var raw=chosen!==undefined?chosen:e.inp.value;
    if(typeof raw==='string')raw=raw.replace(/\s*[\r\n]+\s*/g,' ');
    if(chosen===undefined&&e.col.t==='pick'&&e.opts&&e.opts.length&&(e.all||String(raw).trim()!=='')){
      var exact=e.opts.filter(function(o){return o.a.toLowerCase()===String(raw).trim().toLowerCase();})[0];raw=(exact||e.opts[e.hi]).v;}
    var empty=typeof raw!=='object'&&String(raw).trim()==='';
    if(!(typeof S.sel==='string'&&empty)){snap();var r=rowFor(S.sel);S.sel=r.id;apply(r,e.col,raw);}
  }
  grid.focus();
  if(dr||dc)move(dr||0,dc||0);else render();
}
function clearCell(){var r=typeof S.sel==='string'?null:byId(S.sel),col=curCol();if(!r||!editable(r,col)||col.k==='p')return;snap();if(col.k==='d')r.d='';else if(col.k==='px')r.px='';else if(col.k==='t')r.t=null;else apply(r,col,'');render();}
function dupRow(){var r=typeof S.sel==='string'?null:byId(S.sel);if(!r||r.auto)return;snap();var n=JSON.parse(JSON.stringify(r));n.id=uid++;n.sfId=null;n.fromHist=null;n.st=null;var rows=sh().rows;rows.splice(rows.indexOf(r)+1,0,n);S.sel=n.id;render();}
function delRow(){var r=typeof S.sel==='string'?null:byId(S.sel);if(!r||r.auto)return;snap();var L=layout(),i=L.nav.indexOf(S.sel),rows=sh().rows;rows.splice(rows.indexOf(r),1);S.sel=L.nav[i+1];render();}

grid.addEventListener('click',function(ev){
  var b=ev.target.closest('button[data-act]');if(!b)return;
  if(S.edit)endEdit(true);
  S.sel=+b.getAttribute('data-id');
  if(b.getAttribute('data-act')==='dup')dupRow();else delRow();
  grid.focus();});
grid.addEventListener('mousedown',function(ev){
  if(ev.target.closest('button[data-act]'))return;
  var tg=ev.target.closest('[data-toggle]');if(tg){if(S.edit)endEdit(true);var sh0=sh();sh0.shut=sh0.shut||{};var f=tg.closest('tr').getAttribute('data-fam');sh0.shut[f]=!tg.closest('tr').classList.contains('shut');if(typeof S.sel==='string'&&famOfSel(S.sel)===f)S.sel=null;render();grid.focus();ev.preventDefault();return;}
  var td=ev.target.closest('td[data-k]');if(!td||ev.target.tagName==='INPUT'||ev.target.tagName==='TEXTAREA')return;
  var sel=td.parentNode.getAttribute('data-sel');if(!sel||sel==='null')return;
  if(S.edit)endEdit(true);
  var add=/^(new|shut):/.test(sel);
  // one click on a text cell (Description, Prefix) opens it for editing, with the cursor where the click landed
  var kk=td.getAttribute('data-k'),text=!add&&(kk==='d'||kk==='px'),caret=null;
  if(text){try{
    var doc=td.ownerDocument,rg=doc.caretRangeFromPoint?doc.caretRangeFromPoint(ev.clientX,ev.clientY):null,pos=!rg&&doc.caretPositionFromPoint?doc.caretPositionFromPoint(ev.clientX,ev.clientY):null;
    var node=rg?rg.startContainer:pos?pos.offsetNode:null,off=rg?rg.startOffset:pos?pos.offset:null;
    if(node&&node.nodeType===3&&td.contains(node)&&td.childNodes.length===1)caret=off;
  }catch(x){caret=null;}}
  S.sel=add?sel:+sel;S.k=add?'p':td.getAttribute('data-k');render();grid.focus();ev.preventDefault();
  var c=curCol();
  // an add row opens its product list (or adds the line when the group has one product);
  // a filled Product or Type of Days cell opens its list too, with the current choice highlighted
  // every editable cell opens on one click: text at the click point, numbers with the value selected so typing replaces it
  if(add||(c&&c.t==='pick'))startEdit();else startEdit(undefined,text?caret:null);});
grid.addEventListener('dblclick',function(ev){if(ev.target.closest('td[data-k]')&&!S.edit)startEdit();});
pick.addEventListener('mousedown',function(ev){var d=ev.target.closest('div[data-i]');if(!d||!S.edit)return;ev.preventDefault();endEdit(true,0,1,S.edit.opts[+d.getAttribute('data-i')].v);});
grid.addEventListener('focus',function(){gridFocus=true;});
grid.addEventListener('blur',function(){gridFocus=false;});
onRoot('keydown',function(ev){
  var e=S.edit,k=ev.key,mod=ev.ctrlKey||ev.metaKey;
  if(S.busy)return;
  if(e){
    if(k==='Escape'){ev.preventDefault();endEdit(false);}
    else if(k==='Enter'){ev.preventDefault();endEdit(true,1,0);}
    else if(k==='Tab'){ev.preventDefault();endEdit(true);tabMove(ev.shiftKey);}
    else if(e.col.t==='pick'&&(k==='ArrowDown'||k==='ArrowUp')&&e.opts){ev.preventDefault();e.hi=Math.max(0,Math.min(e.opts.length-1,e.hi+(k==='ArrowDown'?1:-1)));showPick();}
    return;
  }
  if(!gridFocus)return;
  if(mod&&(k==='z'||k==='Z')){ev.preventDefault();ev.shiftKey?redo():undo();return;}
  if(mod&&(k==='y'||k==='Y')){ev.preventDefault();redo();return;}
  if(mod&&(k==='d'||k==='D')){ev.preventDefault();if(!ev.repeat)dupRow();return;}
  if(mod&&(k==='Backspace'||k==='Delete')){ev.preventDefault();if(!ev.repeat)delRow();return;}
  if(mod||ev.altKey)return;
  if(k==='ArrowDown'){ev.preventDefault();move(1,0);}
  else if(k==='ArrowUp'){ev.preventDefault();move(-1,0);}
  else if(k==='ArrowRight'){ev.preventDefault();move(0,1);}
  else if(k==='ArrowLeft'){ev.preventDefault();move(0,-1);}
  else if(k==='Tab'){if(tabMove(ev.shiftKey))ev.preventDefault();}
  else if(k==='Enter'||k==='F2'){ev.preventDefault();startEdit();}
  else if(k==='Delete'||k==='Backspace'){ev.preventDefault();clearCell();}
  else if(k.length===1){ev.preventDefault();startEdit(k);}
});
/* paste a block from Excel: tabs between cells, one line per row, in the column order of the section you are in */
onRoot('paste',function(ev){
  if(S.busy||(!gridFocus&&!(S.edit&&ev.target===S.edit.inp)))return;
  var txt=(ev.clipboardData||window.clipboardData).getData('text');if(!txt)return;
  if(S.edit&&!/[\t\n]/.test(txt.replace(/\r?\n$/,'')))return;      // a single value into an open cell: let the input take it
  ev.preventDefault();if(S.edit)endEdit(false);
  var lines=txt.replace(/\r/g,'').replace(/\n$/,'').split('\n');
  var sec=secOfSel(S.sel),cols=COLS[sec],c0=0;cols.forEach(function(c,j){if(c.k===S.k)c0=j;});
  var fam=famOfSel(S.sel),L=layout(),ids=[];(sec==='lab'?L.lab:L.oth).forEach(function(g){if(g.name===fam)g.rows.forEach(function(r){ids.push(r.id);});});
  var start=typeof S.sel==='string'?ids.length:ids.indexOf(S.sel),n=0,first=null;
  snap();
  lines.forEach(function(line,li){
    var cells=line.split('\t');if(cells.join('').trim()==='')return;
    var r=(start+li<ids.length)?byId(ids[start+li]):rowFor('new:'+sec+':'+fam);if(first==null)first=r.id;
    cells.forEach(function(v,ci){var col=cols[c0+ci];if(!col||col.calc)return;if(col.k==='p'||col.k==='px'||col.k==='d'){if(col.k!=='p'||v.trim())apply(r,col,v);}else if(String(v).trim()!=='')apply(r,col,v);});
    n++;});
  if(first!=null)S.sel=first;
  var badN=sh().rows.filter(function(r){return r.bad;}).length;
  note('Pasted '+n+' row'+(n===1?'':'s')+'.'+(badN?' '+badN+' product'+(badN>1?'s':'')+' shown in red '+(badN>1?'are':'is')+' not in this group: pick from the list, or paste under the right group.':''));
  render();
});
/* messages go out as Salesforce toasts */
function note(t,bad){if(t&&hooks.toast)hooks.toast(t,bad?'error':'info');}
/* The same four actions float above the quote tabs, so they are in reach without scrolling to the header. */
function floatPairs(){return [['f-undo','b-undo'],['f-save','save'],['f-redo','b-redo'],['f-hist','hist']];}
floatPairs().forEach(function(f){$(f[0]).onclick=function(){$(f[1]).click();};});
$('b-undo').onclick=function(){undo();grid.focus();};
$('b-redo').onclick=function(){redo();grid.focus();};
/* what Save sends: only the lines that were added, changed or removed, per quote */
function changes(){
  return {quotes:S.sheets.map(function(q){
    var om={},adds=[],upd=[],del=[],kept={};
    JSON.parse(q.orig).forEach(function(r){om[r.id]=r;});
    q.rows.forEach(function(r){
      if(r.auto||!r.p)return;
      var line={id:null,p:r.p,px:r.px||null,d:r.d||null,q:r.q,c:r.c,t:r.t,cr:r.cr,he:r.he,hist:r.sfId?null:(r.fromHist||null)},was=om[r.id];
      if(r.sfId&&was&&was.p===r.p){kept[r.sfId]=1;if(JSON.stringify(was)!==JSON.stringify(r)){line.id=r.sfId;upd.push(line);}}
      else adds.push(line);                       // new line, or the product was swapped: the old line is removed below
    });
    Object.keys(om).forEach(function(k){var r=om[k];if(r.sfId&&!r.auto&&!kept[r.sfId])del.push(r.sfId);});
    return {id:q.sfId||null,src:q.sfId?null:(q.src||null),name:q.name,primary:q.primary&&!q.primary0,adds:adds,updates:upd,deletes:del};
  }),removes:S.removed.slice()};
}
$('save').onclick=function(){
  if(S.edit)endEdit(true);
  sh().shut={};render();                       // open every group so a cell that needs fixing cannot hide in a closed one
  var bad=grid.querySelectorAll('td.err').length,un=sh().rows.filter(function(r){return !r.auto&&!r.p&&(r.d||r.px);}).length;
  if(bad){note('Fix the '+bad+' outlined cell'+(bad>1?'s':'')+' before saving.',true);grid.focus();return;}
  if(!dirty()){grid.focus();return;}
  S.busy=true;render();
  hooks.save(changes(),{activeName:sh().name}).catch(function(msg){S.busy=false;render();note('Not saved. '+msg,true);});
};
/* ---- history of saved changes ---- */
var histAll=false,histRows=null;
function drawHist(){
  var box=$('histbox'),q=sh(),rows=(histRows||[]).filter(function(h){return histAll||!q.sfId||h.quoteId===q.sfId;});
  var body;
  if(histRows===null)body='<p class="empty">Loading…</p>';
  else if(!rows.length)body='<p class="empty">'+(histAll?'No changes have been saved from the Cost Grid for these quotes yet.':'No changes have been saved from the Cost Grid for this quote yet.')+'</p>';
  else{
    // one block per press of Save (per quote): when, who and what the quote came to, then the changes made
    var blocks=[],at={};
    rows.forEach(function(h){var k=(h.saveId||h.changedAt)+'|'+h.quoteId;if(at[k]===undefined){at[k]=blocks.length;blocks.push({first:h,items:[]});}blocks[at[k]].items.push(h);});
    body='<div class="scroll">'+blocks.map(function(bk){
      var h=bk.first,when=h.changedAt?new Date(h.changedAt):null;
      return '<section class="save"><h3><span class="when">'+(when?esc(when.toLocaleString([], {dateStyle:'medium',timeStyle:'short'})):'')+'</span><span class="who">'+esc(h.changedBy||'')+'</span>'
        +(histAll?'<span class="qn">'+esc(h.quoteName||'')+'</span>':'')
        +'<span class="n">'+bk.items.length+' change'+(bk.items.length===1?'':'s')+'</span>'
        +(h.quotePrice==null?'':'<span class="tot" title="Totals of the quote straight after this save"><span>Quote cost <b>$'+fmt(h.quoteCost,'money')+'</b></span><span>Quote price <b>$'+fmt(h.quotePrice,'money')+'</b></span></span>')+'</h3>'
        +'<table><tbody>'+bk.items.map(function(x){var kind=/removed/i.test(x.action||'')?'out':(/added|put back|created/i.test(x.action||'')?'in':'');return '<tr><td class="what"><span class="tag '+kind+'">'+esc(x.action||'')+'</span></td><td class="line">'+esc([x.product,x.description].filter(Boolean).join(' · '))+'</td><td class="chg">'+esc(x.details||'')+'</td><td class="btn">'+putBack(x,(histRows||[]).indexOf(x))+'</td></tr>';}).join('')+'</tbody></table></section>';
    }).join('')+'</div>';
  }
  box.innerHTML='<div class="panel" role="dialog" aria-modal="true" aria-label="Cost change history"><div class="hd"><h2>Cost change history</h2><label><input type="checkbox" id="histall"'+(histAll?' checked':'')+'> All quotes in this group</label><button type="button" class="slds-button" id="histclose">Close</button></div>'+body+'<p class="foot">Changes saved from this Cost Grid only. Lines changed on other screens or by integrations are not listed.</p></div>';
  box.className='on';
  $('histclose').onclick=closeHist;$('histall').onchange=function(){histAll=this.checked;drawHist();};
}
// a removed line can be put back: it returns to the grid as a new, unsaved line on the quote it came from
function putBack(h,i){
  if(h.action!=='Line removed'||!h.restore)return '';
  var d;try{d=JSON.parse(h.restore);}catch(x){return '';}
  if(S.sheets.some(function(q){return q.rows.some(function(r){return r.fromHist===h.id;});}))return '<button type="button" class="slds-button" disabled title="Back on the quote. Save to keep it.">Added</button>';
  if(!S.sheets.some(function(q){return q.sfId===h.quoteId;}))return '<span class="done" title="That quote is no longer in this group">Quote removed</span>';
  if(!P[d.p]||!P[d.p].pick)return '<span class="done" title="This product can no longer be added to quotes">Product retired</span>';
  return '<button type="button" class="slds-button" data-back="'+i+'">Put back</button>';
}
$('histbox').addEventListener('click',function(ev){
  var b=ev.target.closest('button[data-back]');if(!b)return;
  var h=histRows[+b.getAttribute('data-back')],d=JSON.parse(h.restore),lab=!!P[d.p].lab,si=0;
  S.sheets.forEach(function(q,i){if(q.sfId===h.quoteId)si=i;});
  if(S.edit)endEdit(false);
  S.si=si;snap();
  var cr=lab?(d.cr||1):null,r=mkRow({fromHist:h.id,p:d.p,px:d.px||'',d:d.d||'',q:lab?round2(cr*(d.he||0)):d.q,c:lab?null:d.c,t:lab?d.t:null,cr:cr,he:lab?d.he:null,sec:lab?'lab':'oth'});
  sh().rows.push(r);sh().shut=sh().shut||{};sh().shut[P[d.p].g]=false;
  S.sel=r.id;S.k='d';
  render();drawHist();                       // the panel stays open; the entry's button now reads Added
  var done=$('histclose');if(done)done.focus();
  note('"'+(d.d||P[d.p].n)+'" added');
});
function closeHist(){var box=$('histbox');box.className='';box.innerHTML='';grid.focus();}
$('hist').onclick=function(){
  histRows=null;drawHist();$('histclose').focus();
  hooks.history().then(function(rows){histRows=rows||[];if($('histbox').className==='on'){drawHist();$('histclose').focus();}}).catch(function(msg){closeHist();note('The history could not be loaded. '+msg,true);});
};
$('histbox').addEventListener('mousedown',function(ev){if(ev.target===$('histbox'))closeHist();});
$('histbox').addEventListener('keydown',function(ev){ev.stopPropagation();if(ev.key==='Escape')closeHist();});
var leave=0;
$('back').onclick=function(){
  if(dirty()&&Date.now()-leave>6000){leave=Date.now();note('You have unsaved changes. Save first, or click Back to Quote again to leave without saving.',true);return;}
  hooks.back(sh().sfId||D.quoteId);
};
/* ---- quote tabs: switch, add, and the actions menu on the active tab ---- */
var menu=document.createElement('div');menu.id='tabmenu';menu.setAttribute('role','menu');root.appendChild(menu);
function closeMenu(){menu.style.display='none';menu.innerHTML='';}
function openMenu(confirmDelete){
  var q=sh(),tab=$('tabs').querySelector('button.on');if(!tab)return;
  var only=S.sheets.length<2,full=S.sheets.length>=MAXQ,h;
  if(confirmDelete)h='<div class="ask">Remove "'+esc(q.name)+'" from this quote group?</div><button type="button" data-m="del2" class="danger">Remove quote</button><button type="button" data-m="cancel">Cancel</button>';
  else h='<button type="button" data-m="clone"'+(full?' disabled title="A quote group holds up to '+MAXQ+' quotes"':'')+'>Clone</button>'
    +'<button type="button" data-m="rename">Rename</button>'
    +(q.primary?'':'<button type="button" data-m="sync">Sync (make primary)</button>')
    +'<button type="button" data-m="del"'+(q.primary?' disabled title="The primary quote cannot be deleted. Sync another quote first."':(only?' disabled title="This is the only quote in the group"':''))+'>Delete</button>';
  menu.innerHTML=h;menu.style.display='block';
  var b=tab.getBoundingClientRect();menu.style.left=b.left+'px';menu.style.bottom=(window.innerHeight-b.top+2)+'px';
  var first=menu.querySelector('button:not([disabled])');if(first)first.focus();
}
function renameTab(i){
  var b=$('tabs').querySelector('button[data-s="'+i+'"]');if(!b)return;
  var q=S.sheets[i],inp=document.createElement('input');
  inp.type='text';inp.id='tab-rename';inp.value=q.name;inp.maxLength=120;inp.setAttribute('aria-label','Quote name');
  b.replaceWith(inp);inp.focus();inp.select();
  var done=false,finish=function(keep){if(done)return;done=true;var v=inp.value.trim();if(keep&&v&&v!==q.name){q.name=v;q.renamed=!!q.sfId&&v!==q.name0;note('Quote renamed to "'+v+'". Save to keep the new name.');}render();grid.focus();};
  inp.addEventListener('keydown',function(e){e.stopPropagation();if(e.key==='Enter'){e.preventDefault();finish(true);}else if(e.key==='Escape'){e.preventDefault();finish(false);}});
  inp.addEventListener('blur',function(){finish(true);});
}
function cloneTab(){
  if(S.sheets.length>=MAXQ){note('A quote group holds up to '+MAXQ+' quotes.',true);return;}
  var c=JSON.parse(JSON.stringify(sh().rows)).filter(function(r){return r.code!=='Use Tax';});c.forEach(function(r){r.id=uid++;r.sfId=null;r.fromHist=null;r.st=null;});
  S.sheets.push({sfId:null,src:sh().sfId||sh().src||null,name:('Copy of '+sh().name).slice(0,120),primary:false,primary0:false,rows:c,orig:'[]',undo:[],redo:[]});S.si=S.sheets.length-1;
  S.sel=null;S.k='p';render();note('Quote cloned with its details. Save to create it in Salesforce.');
}
menu.addEventListener('click',function(ev){
  var b=ev.target.closest('button[data-m]');if(!b||b.disabled)return;var m=b.getAttribute('data-m'),q=sh();
  if(m==='del'){openMenu(true);return;}
  closeMenu();
  if(m==='clone')cloneTab();
  else if(m==='rename')renameTab(S.si);
  else if(m==='sync'){S.sheets.forEach(function(x){x.primary=false;});q.primary=true;render();note('"'+q.name+'" will be the primary quote, synced to the opportunity, when you save.');grid.focus();}
  else if(m==='del2'){if(q.sfId)S.removed.push(q.sfId);S.sheets.splice(S.si,1);S.si=Math.max(0,S.si-1);S.sel=null;S.k='p';render();note('Quote removed'+(q.sfId?'. Save to apply; reload the page to bring it back.':'.'));grid.focus();}
  else grid.focus();
});
menu.addEventListener('keydown',function(ev){ev.stopPropagation();if(ev.key==='Escape'){closeMenu();grid.focus();}});
onRoot('mousedown',function(ev){if(menu.style.display==='block'&&!ev.target.closest('#tabmenu')&&!ev.target.closest('[data-menu]'))closeMenu();});
$('tabs').addEventListener('click',function(ev){
  if(S.busy)return;
  if(ev.target.closest('[data-menu]')){if(S.edit)endEdit(true);if(menu.style.display==='block')closeMenu();else openMenu(false);return;}
  var b=ev.target.closest('button[data-s]');if(!b)return;if(S.edit)endEdit(true);closeMenu();var v=b.getAttribute('data-s');
  if(v==='help'){S.help=!S.help;try{window.localStorage.setItem('quote-cost-grid-help',S.help?'1':'0');}catch(x){}root.classList.toggle('showhelp',S.help);render();placeFoot();return;}
  if(v==='new'){S.sheets.push({sfId:null,name:'New quote '+(S.sheets.length+1),primary:false,primary0:false,rows:[],orig:'[]',undo:[],redo:[]});S.si=S.sheets.length-1;}
  else S.si=+v;
  S.sel=null;S.k='p';note('');render();grid.focus();});
$('tabs').addEventListener('dblclick',function(ev){
  var b=ev.target.closest('button[data-s]');if(!b||isNaN(+b.getAttribute('data-s'))||ev.target.closest('[data-menu]'))return;
  renameTab(+b.getAttribute('data-s'));
});
/* The tab bar is fixed to the bottom of the window. Rest it on top of whatever Salesforce pins there
   (the utility bar with Macros, Notes, History...) and leave room under the last line so nothing hides behind it. */
function placeFoot(){
  var foot=$('foot'),wrap=$('wrap'),lift=0;if(!foot)return;
  try{
    foot.style.pointerEvents='none';
    var el=document.elementFromPoint(12,window.innerHeight-3),bar=null;
    while(el&&el!==document.body&&el!==document.documentElement){
      if(root.contains(el))break;
      var r=el.getBoundingClientRect();
      if(r.height<=72&&r.width>=window.innerWidth*0.6&&r.bottom>=window.innerHeight-2)bar=r;
      el=el.parentElement;
    }
    if(bar)lift=Math.max(0,Math.round(window.innerHeight-bar.top));
  }catch(x){lift=0;}
  foot.style.pointerEvents='';
  root.style.setProperty('--qg-foot-bottom',lift+'px');
  /* Leave room under the last line for the tabs and the floating buttons, so the end of the page scrolls clear of both. */
  var fab=$('fab');
  if(wrap)wrap.style.paddingBottom=(foot.offsetHeight+(fab?fab.offsetHeight+32:0)+16)+'px';
}
window.addEventListener('resize',placeFoot);
var onLeave=function(ev){if(dirty()&&!S.busy){ev.preventDefault();ev.returnValue='';return '';}};
window.addEventListener('beforeunload',onLeave);
var onScroll=function(ev){hideTip();if(ev.target===pick||!S.edit||S.edit.col.t!=='pick')return;var b=S.edit.inp.getBoundingClientRect();pick.style.left=b.left+'px';pick.style.top=b.bottom+'px';};
window.addEventListener('scroll',onScroll,true);

render();
placeFoot();setTimeout(placeFoot,400);
if(opts.message)note(opts.message);
return {destroy:function(){offs.forEach(function(off){off();});window.removeEventListener('scroll',onScroll,true);window.removeEventListener('resize',placeFoot);window.removeEventListener('beforeunload',onLeave);closeMenu();},note:note,isDirty:dirty};
}
