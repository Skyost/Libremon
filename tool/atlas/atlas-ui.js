(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const icons = {
    review: 'M6 3H3v4m15-4h3v4M3 17v4h4m14-4v4h-4M7 12l3 3 6-7',
    search: 'M16 16l5 5M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0',
    close: 'M6 6l12 12M6 18L18 6',
    plus: 'M4 12h16M12 4v16', minus: 'M4 12h16',
    sun: 'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0M12 1v2m0 18v2M1 12h2m18 0h2M4 4l1.5 1.5m13 13L20 20M4 20l1.5-1.5m13-13L20 4',
    moon: 'M21 14A9 9 0 0 1 10 3a9 9 0 1 0 11 11Z',
    split: 'M12 2v20M8 5H3v14h5M16 5h5v14h-5M8 10l-2 2 2 2m8-4 2 2-2 2',
    pin: 'M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 0 1 16 0ZM15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0',
    help: 'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M9 9a3 3 0 1 1 5 2l-2 2v1m0 3v.1',
    back:'M20 12H4m7-7-7 7 7 7',
    world:'M2 12h20M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 2c-6 5-6 15 0 20 6-5 6-15 0-20Z',
    tag:'M3 4v8l9 9 9-9-9-9H4Zm5 4h.1',
    seams:'M3 5h6M3 19h6m6-14h6m-6 14h6M12 2v4m0 4v4m0 4v4M2 12h5m-2-2 2 2-2 2m17-2h-5m2-2-2 2 2 2',
    door:'M3 21h18M5 21V3h14v18M14 12h1',
    block:'M4 4h16v16H4Zm0 10L14 4M9 20 20 9M4 8l4-4m8 16 4-4',
    grid:'M3 3h18v18H3Zm0 6h18M3 15h18M9 3v18m6-18v18',
    link:'M8 12l-3 3a4 4 0 1 0 6 6l4-4M9 7l4-4a4 4 0 1 1 6 6l-3 3m-8 4 8-8'
  };
  const icon = key => '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + icons[key] + '"/></svg>';
  document.querySelectorAll('[data-icon]').forEach(el => {el.innerHTML = icon(el.dataset.icon);});
  const data = window.ATLAS;
  const maps = new Map(data.maps.map(m => [m.id, m]));
  const outside = data.maps.filter(m => m.x !== undefined);
  const norm = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]/g, '');
  const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
  document.title = 'Atlas · ' + data.title;
  $('project').textContent = data.title.toUpperCase();
  const nativeWidth = data.size[0], chunk = data.chunk;
  const [dayLabel, nightLabel] = data.hours.map(h => h + ' h');
  const regions = Object.entries(data.regions || {});
  const regionButtons = new Map([['all', $('all')]]);
  for (const [i, [name]] of regions.entries()) {
    if (!outside.some(m => m.region === name)) continue;
    const button = btn(name, () => region(i));
    $('regions').append(button);
    regionButtons.set(i, button);
  }
  const measure = m => ({x:m.x || 0, y:m.y || 0, w:m.w, h:m.h});
  for (const m of data.maps) {
    m.search = [m.title, m.id, m.code].map(norm);
    m.cells = atob(m.cells);
    m.external = m.x !== undefined;
    m.x ??= 0;
    m.y ??= 0;
  }
  const joins = data.seams.map(([key, face, lo, hi, other, shift], i) => {
    const m=maps.get(key), to=maps.get(other), vertical=face==='right'||face==='left';
    const x=m.x+(vertical?(face==='right'?m.w:0):lo);
    const y=m.y+(vertical?lo:(face==='down'?m.h:0));
    const dx=vertical?0:hi-lo+1, dy=vertical?hi-lo+1:0;
    return {m,to,x,y,dx,dy,i,title:m.title+' ↔ '+to.title,search:norm(m.title+to.title)};
  });
  const canvas = $('chart'), ctx = canvas.getContext('2d',{alpha:false});
  const mini = $('mini').querySelector('canvas'), mc = mini.getContext('2d');
  const panel=$('panel'), contents=$('contents'), finder=$('query'), results=$('results');
  let W, H, dpr, cx=0, cy=0, zoom=1, interior=null, activeRegion='all', activePoint=null;
  let night=false, compare=false, split=.5, focusEdge=null, hovering=null;
  let scheduled=false, idleTimer, lastStatus='', drag=null, searchHits=[], cursor=0;
  const layers = {labels:true, edges:false, doors:false, solid:false, grid:false};
  const ratio = data.size[1]/data.size[0], trail = [];
  const visibleMaps = () => interior ? [interior] : outside;
  const X = x => W/2 + zoom*(x-cx), Y = y => H/2 + zoom*ratio*(y-cy);
  const ux = x => cx+(x-W/2)/zoom, uy = y => cy+(y-H/2)/(zoom*ratio);
  const at = (x,y) => {
    const m = visibleMaps().find(m => x>=m.x && y>=m.y && x<m.x+m.w && y<m.y+m.h);
    return m ? {m,x:Math.floor(x-m.x),y:Math.floor(y-m.y)} : null;
  };
  const point = e => {const r=canvas.getBoundingClientRect();return {x:e.clientX-r.left,y:e.clientY-r.top};};
  const coord = p => p.m.title+' · '+p.x+', '+p.y;
  const kind = p => p.m.cells.charCodeAt(p.y*p.m.w+p.x);
  const terrain = p => data.kinds[kind(p)>>2];
  const state = () => ({cx,cy,zoom,interior,activeRegion,focusEdge,activePoint});
  function remember(){
    trail.push(state());
    if(trail.length>80)trail.shift();
    $('back').hidden=false;
  }
  function back(){
    if(!trail.length)return;
    const s=trail.pop();
    cx=s.cx; cy=s.cy; zoom=s.zoom; interior=s.interior;
    activeRegion=s.activeRegion; focusEdge=s.focusEdge; activePoint=s.activePoint;
    $('back').hidden=!trail.length;
    hidePanel(); redraw();
  }
  const bounds = list => {
    const x=Math.min(...list.map(m=>m.x)), y=Math.min(...list.map(m=>m.y));
    return {x,y,w:Math.max(...list.map(m=>m.x+m.w))-x,h:Math.max(...list.map(m=>m.y+m.h))-y};
  };
  const world = bounds(outside);
  const group = id => id==='all' ? outside : outside.filter(m => m.region===regions[id][0]);
  function fit(b,margin=36) {
    const top=H<480?50:66, bottom=H<480?50:68;
    cx=b.x+b.w/2; cy=b.y+b.h/2;
    zoom=clamp(Math.min((W-2*margin)/b.w,(H-top-bottom)/(b.h*ratio)),.12,90);
  }
  function region(id,save=true){
    if(save)remember();
    interior=activePoint=focusEdge=null; activeRegion=id;
    hidePanel(); fit(bounds(group(id)),W<620?14:40); redraw();
  }
  function go(m,x,y,level,save=true){
    if(save)remember();
    hidePanel(); hideResults();
    interior=m.external ? null : m;
    activeRegion=focusEdge=null;
    if(x===undefined) {
      fit(measure(m),W<620?20:70);
      activePoint=null;
    } else {
      activePoint={m,x,y};
      cx=m.x+x+.5; cy=m.y+y+.5; zoom=level || nativeWidth;
    }
    hovering=null; redraw();
  }
  function goEdge(j){
    remember(); hidePanel(); hideResults();
    activePoint=activeRegion=interior=null;
    focusEdge=j;
    cx=j.x+j.dx/2; cy=j.y+j.dy/2;
    zoom=clamp(Math.min((W-70)/(j.dx+12),(H-120)/((j.dy+12)*ratio)),5,44);
    setLayer('edges',true);
    toast(j.title+'   ·   '+(j.i+1)+' / '+joins.length);
    redraw();
  }
  // The atlas uses independent map cameras. A native single-frame view
  // is the authority for occlusion, parallax and shadows at a crossing.
  const camera=$('camera');
  let fromB=false;
  const comparisons=data.comparisons||[], diagnostics=data.review||{};
  const planes=diagnostics.layers||[], issues=diagnostics.findings||[];
  const flagged=joins.filter(j=>comparisons[j.i]?.review)
    .sort((a,b)=>comparisons[b.i].score-comparisons[a.i].score);
  const reviewBtn=$('audit');
  reviewBtn.hidden=!planes.length&&!comparisons.length&&!issues.length;
  reviewBtn.onclick=showReview;
  let plane=null, highlight=false;
  $('frame').style.setProperty('--camera-ratio',data.window[0]/data.window[1]);
  $('highlight').onclick=()=>{highlight=!highlight;paintDifferences(focusEdge.i);};

  function paintDifferences(index){
    const comparison=comparisons[index];
    $('difference').hidden=!comparison;
    const mask=$('marks');
    mask.hidden=!comparison||!highlight;
    if(!comparison)return;
    const {marks,pixels}=comparison.views[night?1:0];
    const [w,h]=data.window;
    const amount=(100*pixels/(w*h)).toLocaleString('fr-FR',{maximumFractionDigits:2});
    const number=comparison.persistent.toLocaleString('fr-FR');
    $('score').textContent=amount+' % des pixels diffèrent · '+number+' aux deux heures';
    $('highlight').setAttribute('aria-pressed',String(highlight));
    if(!highlight)return;
    mask.width=w;mask.height=h;
    const pen=mask.getContext('2d');
    pen.fillStyle='#ff3e80a8';
    for(const rect of marks)pen.fillRect(...rect);
  }

  function gridFor(layer,m){
    const encoded=layer?.grids[m.id];
    if(!encoded)return '';
    layer.cache??=new Map();
    if(!layer.cache.has(m))layer.cache.set(m,atob(encoded));
    return layer.cache.get(m);
  }
  function reading(layer,p){
    const grid=gridFor(layer,p.m);
    return grid&&layer.colors[grid.charCodeAt(p.y*p.m.w+p.x)-1]?.[0];
  }
  function choose(layer){
    plane=layer;
    reviewBtn.setAttribute('aria-pressed',String(!!layer));
    updateLegend();
    redraw();
  }
  function showReview(){
    const filters=el('div',undefined,'filters');
    for(const layer of planes){
      const button=btn(layer.name,()=>{choose(plane===layer?null:layer);showReview();});
      button.setAttribute('aria-pressed',String(layer===plane));
      filters.append(button);
    }
    const items=[filters];
    if(plane)items.push(actions(btn('Voir le plan',hidePanel),btn('Retirer le calque',()=>{choose(null);showReview();})));
    if(planes.length)items.push(el('p','Un calque à la fois. Cliquez sur une case pour lire toutes les mesures. Les ombres sont relevées à '+dayLabel+'.'));
    if(comparisons.length){
      items.push(el('h3',flagged.length+' raccords à examiner sur '+joins.length),
        el('p','Les vues sont comparées à heure identique. Les écarts près du passage et ceux visibles de jour comme de nuit sont prioritaires. Un reflet ou une animation peuvent aussi créer un écart.'));
      for(const j of flagged){
        const c=comparisons[j.i];
        items.push(row(j.title,c.persistent.toLocaleString('fr-FR')+' pixels différents aux deux heures','Voir ↗',()=>{
          highlight=true;
          time(c.views[1].pixels>c.views[0].pixels);
          showEdge(j.i);
        }));
      }
      items.push(actions(btn('Tous les raccords',()=>{setLayer('edges',true);showSeams();})));
    }
    if(issues.length){
      items.push(el('h3','Terrain · '+issues.length));
      for(const [id,x,y,rule,detail,error] of issues){
        const m=maps.get(id);
        items.push(row(m.title+' · '+x+', '+y,rule+' · '+detail,error?'Erreur':'Vérifier',()=>{
          go(m,x,y,nativeWidth);
          inspect({m,x,y});
        }));
      }
    }
    show('Contrôle visuel','Diagnostic',...items);
  }
  function showEdge(idx,reverse=false){
    const j=joins[(idx+joins.length)%joins.length];
    if(j!==focusEdge)goEdge(j);
    fromB=reverse;
    $('edgeNo').textContent='Passage '+(j.i+1)+' / '+joins.length;
    $('fromA').textContent='Depuis '+j.m.title;
    $('fromB').textContent='Depuis '+j.to.title;
    $('fromA').setAttribute('aria-pressed',String(!fromB));
    $('fromB').setAttribute('aria-pressed',String(fromB));
    $('edgeTime').textContent=night?nightLabel:dayLabel;
    const digest=data.crossings[j.i][(fromB?2:0)+(night?1:0)];
    const path='tiles/'+digest+'/0-0.webp';
    $('shot').src=window.PLATES?window.PLATES[path]:path;
    paintDifferences(j.i);
    if(!camera.open)camera.showModal();
  }
  $('openEdge').onclick=()=>showEdge(focusEdge.i);
  $('leaveEdge').onclick=()=>{focusEdge=null;redraw();};
  $('dismiss').onclick=()=>camera.close();
  $('edgePrev').onclick=()=>showEdge(focusEdge.i-1);
  $('edgeNext').onclick=()=>showEdge(focusEdge.i+1);
  $('edgeTime').onclick=()=>{time(!night);showEdge(focusEdge.i,fromB);};
  $('fromA').onclick=()=>showEdge(focusEdge.i);
  $('fromB').onclick=()=>showEdge(focusEdge.i,true);
  function changeZoom(k,x=W/2,y=H/2){
    const a=ux(x), b=uy(y);
    zoom=clamp(k,.12,160);
    cx=a-(x-W/2)/zoom; cy=b-(y-H/2)/(zoom*ratio);
    activeRegion=null; redraw();
  }
  function resize(){
    W=canvas.clientWidth;H=canvas.clientHeight;
    dpr=Math.min(window.devicePixelRatio || 1,2);
    canvas.width=Math.round(W*dpr);canvas.height=Math.round(H*dpr);
    if(activeRegion!==null)region(activeRegion,false);
    redraw();
  }
  function toast(message){
    clearTimeout(idleTimer);$('notice').textContent=message;$('notice').hidden=false;
    idleTimer=setTimeout(()=>{$('notice').hidden=true;},3000);
  }
  function redraw(){
    if(!scheduled){scheduled=true;requestAnimationFrame(draw);}
  }

  // Cache decoded chunks by pixel count. Defer native images when the
  // user is skimming the overview and draw the reduced plate underneath.
  const cache=new Map(), failures=new Set();
  let requests=new Set(), pending=0, bytes=0;
  function getTile(src) {
    const v=cache.get(src);
    if (!v){if(!failures.has(src))requests.add(src);return null;}
    cache.delete(src);cache.set(src,v);
    return v.ready?v.img:null;
  }
  function fetchTiles(){
    for(const src of requests){
      if(pending>=10)break;
      requests.delete(src);
      if(cache.has(src)||failures.has(src))continue;
      const img=new Image(), record={img,ready:false};
      cache.set(src,record);pending++;
      img.onload=()=>{
        record.ready=true;pending--;
        bytes+=img.naturalWidth*img.naturalHeight*4;
        for(const [key,old] of cache){
          if(bytes<180*1024*1024)break;
          if(!old.ready||old===record)continue;
          cache.delete(key);bytes-=old.img.naturalWidth*old.img.naturalHeight*4;
        }
        fetchTiles();redraw();
      };
      img.onerror=()=>{
        pending--;cache.delete(src);failures.add(src);redraw();
        toast('Tuile absente. Vérifiez le dossier tiles de l’atlas.');
      };
      img.src=window.PLATES?window.PLATES[src]:src;
    }
  }
  function terrainMap(m,edition,time) {
    const id=(edition && m.previous || m.images)[time?1:0];
    const base='tiles/'+id+'/';
    const x=X(m.x),y=Y(m.y),w=zoom*m.w,h=zoom*m.h*ratio;
    const snap=v=>Math.round(v*dpr)/dpr;
    function tile(img,l,t,r,b){
      const a=snap(l),c=snap(t);
      ctx.drawImage(img,a,c,snap(r)-a,snap(b)-c);
    }
    const scale=zoom*dpr;
    ctx.imageSmoothingEnabled=true;
    const lower=getTile(base+'overview.webp');
    if(lower)tile(lower,x,y,x+w,y+h);
    else {ctx.fillStyle='#2e5960';ctx.fillRect(x,y,w,h);}
    if (scale<=nativeWidth/10) return;
    if (scale<=nativeWidth*.44 || window.PLATES){
      const medium=getTile(base+'medium.webp');
      if(medium){
        ctx.imageSmoothingEnabled=scale<nativeWidth*.75;
        tile(medium,x,y,x+w,y+h);
      }
      return;
    }
    ctx.imageSmoothingEnabled=scale<nativeWidth;
    for(let i=0;i<m.w;i+=chunk)for(let j=0;j<m.h;j+=chunk){
      const l=X(m.x+i),t=Y(m.y+j),r=X(m.x+Math.min(i+chunk,m.w)),b=Y(m.y+Math.min(j+chunk,m.h));
      if(r<0||b<0||l>W||t>H)continue;
      const img=getTile(base+(i/chunk)+'-'+(j/chunk)+'.webp');
      if(img)tile(img,l,t,r,b);
    }
  }
  const intersects=m=>X(m.x+m.w)>0&&Y(m.y+m.h)>0&&X(m.x)<W&&Y(m.y)<H;
  function segment(x,y,u,v,color,width){
    ctx.strokeStyle=color;ctx.lineWidth=width;ctx.beginPath();
    ctx.moveTo(x,y);ctx.lineTo(u,v);ctx.stroke();
  }
  function backdrop(){
    const sky=ctx.createRadialGradient(W*.42,H*.38,0,W*.42,H*.38,Math.max(W,H)*.77);
    sky.addColorStop(0,interior?'#213446':'#214c5c');
    sky.addColorStop(1,interior?'#0c1826':'#0e2936');
    ctx.fillStyle=sky;ctx.fillRect(0,0,W,H);
    // Faint graticule in the gaps between groups.
    const spacing=64*zoom*(2**Math.ceil(Math.log2(68/(64*zoom))));
    for(let x=X(0)%spacing;x<W;x+=spacing)segment(x,0,x,H,'#c7fcff0d',1);
    for(let y=Y(0)%(spacing*ratio);y<H;y+=spacing*ratio)segment(0,y,W,y,'#c7fcff0d',1);
    if(!interior&&zoom<3){
      ctx.font='600 12px system-ui';ctx.textAlign='center';ctx.textBaseline='middle';
      ctx.fillStyle='#b4d7da';
      for(const [name,[x,y]] of regions)ctx.fillText([...name.toUpperCase()].join('  '),X(x),Y(y));
    }
  }
  function overlay(m){
    const l=X(m.x), t=Y(m.y), z=zoom, v=z*ratio;
    const a=Math.max(0,Math.floor(-l/z)),b=Math.min(m.w,Math.ceil((W-l)/z));
    const c=Math.max(0,Math.floor(-t/v)),d=Math.min(m.h,Math.ceil((H-t)/v));
    const grid=gridFor(plane,m);
    if(grid){
      for(let j=c;j<d;j++){
        for(let i=a;i<b;){
          const k=grid.charCodeAt(j*m.w+i);
          let u=i+1;
          while(u<b&&grid.charCodeAt(j*m.w+u)===k)u++;
          if(k){
            ctx.fillStyle=plane.colors[k-1][1]+'90';
            ctx.fillRect(l+i*z,t+j*v,(u-i)*z,v);
          }
          i=u;
        }
      }
    }
    if(layers.solid){
      for(let j=c;j<d;j++){
        for(let i=a;i<b;){
          const k=m.cells.charCodeAt(j*m.w+i)&3;
          let u=i+1;
          while(u<b&&(m.cells.charCodeAt(j*m.w+u)&3)===k)u++;
          if(k){
            ctx.fillStyle=k===1?'#e82d535e':'#2299ff72';
            ctx.fillRect(l+i*z,t+j*v,(u-i)*z,v);
          }
          i=u;
        }
      }
    }
    if(layers.grid&&z>=6){
      for(let i=a;i<=b;i++)segment(l+i*z,t+c*v,l+i*z,t+d*v,'#101d2c66',1);
      for(let j=c;j<=d;j++)segment(l+a*z,t+j*v,l+b*z,t+j*v,'#101d2c66',1);
    }
    if(layers.edges){
      ctx.strokeStyle='#fffddeb3';ctx.lineWidth=1;ctx.setLineDash([5,4]);
      ctx.strokeRect(l,t,m.w*z,m.h*v);ctx.setLineDash([]);
    }
    if(layers.doors&&z>=3){
      for(const [x,y] of m.doors){
        const u=X(m.x+x+.5), j=Y(m.y+y+.5), r=clamp(z*.36,3,12);
        ctx.fillStyle='#45e8c1';ctx.strokeStyle='#0f3934';ctx.lineWidth=1.6;
        ctx.beginPath();ctx.roundRect(u-r,j-r,r*2,r*2,Math.min(r,4));ctx.fill();ctx.stroke();
        if(z>15){
          ctx.strokeRect(u-r/3,j-r*.55,r*.7,r*1.1);
          segment(u-r*.7,j+r*.55,u+r*.7,j+r*.55,'#0f3934',1.5);
        }
      }
    }
  }
  function crossings(){
    for(const j of joins){
      const x=X(j.x),y=Y(j.y),u=X(j.x+j.dx),v=Y(j.y+j.dy);
      const current=j===focusEdge;
      const tint=comparisons[j.i]?.review?'#ff697d':'#ffd06a';
      segment(x,y,u,v,'#18303e',current?8:5);
      segment(x,y,u,v,current?'#ffffff':tint,current?5:3);
      if(zoom<6){
        ctx.fillStyle=current?'white':tint;ctx.strokeStyle='#18303e';ctx.lineWidth=1;
        ctx.beginPath();ctx.arc((x+u)/2,(y+v)/2,current?5:3,0,Math.PI*2);ctx.fill();ctx.stroke();
      }
    }
  }
  const towns = new Set(outside.filter(m => m.landmark).map(m => m.id));
  function labels(list){
    const used=[];
    const sorted=list.slice().sort((a,b)=>Number(towns.has(b.id))-Number(towns.has(a.id)));
    ctx.textAlign='center';ctx.textBaseline='middle';
    for(const m of sorted){
      const city=towns.has(m.id);
      if(!city && zoom<1.6)continue;
      if(zoom>14&&!layers.edges)continue;
      const x=X(m.x+m.w*.5), t=Y(m.y), b=Y(m.y+m.h);
      const y=zoom>=6?t+18:(b+t)/2;
      if(x<0||x>W||y<0||y>H)continue;
      ctx.font=(city?'650 12px':'550 11px')+' system-ui';
      const w=ctx.measureText(m.title).width+14;
      if(used.some(r=>Math.abs(r.y-y)<25&&Math.abs(r.x-x)<(r.w+w)/2+4))continue;
      used.push({x,y,w});
      ctx.fillStyle=city?'#0a1e26e6':'#14232ec4';
      ctx.beginPath();ctx.roundRect(x-w/2,y-10,w,20,6);ctx.fill();
      ctx.fillStyle=city?'#fffae9':'#e0f6f7';ctx.fillText(m.title,x,y+.5);
    }
  }
  function cross(p){
    const x=X(p.m.x+p.x+.5),y=Y(p.m.y+p.y+.5);
    const w=Math.max(zoom,10),h=Math.max(zoom*ratio,10);
    ctx.strokeStyle='#0f1521bb';ctx.lineWidth=4;ctx.strokeRect(x-w/2,y-h/2,w,h);
    ctx.strokeStyle='#ffeb94';ctx.lineWidth=2;ctx.strokeRect(x-w/2,y-h/2,w,h);
  }
  function draw(){
    scheduled=false; requests=new Set();
    ctx.setTransform(dpr,0,0,dpr,0,0);
    backdrop();
    const list=visibleMaps().filter(intersects);
    const lights=$('mode').value==='lights';
    for(const m of list)terrainMap(m,false,compare&&lights?true:night);
    if(compare){
      ctx.save();ctx.beginPath();ctx.rect(0,0,W*split,H);ctx.clip();
      for(const m of list)if(X(m.x)<W*split)terrainMap(m,!lights,lights?false:night);
      ctx.restore();
    }
    fetchTiles();
    if(plane||layers.grid||layers.solid||layers.doors||layers.edges)list.forEach(overlay);
    if(layers.edges&&!interior)crossings();
    $('edgeTools').hidden=!(layers.edges&&focusEdge&&data.crossings&&panel.hidden&&!interior);
    if(!$('edgeTools').hidden)$('openEdge').textContent='Caméra du jeu · '+(focusEdge.i+1);
    if(layers.labels)labels(list);
    if(activePoint)cross(activePoint);
    drawNotes();drawMini();status();
    for(const [id,button] of regionButtons)button.classList.toggle('current',activeRegion===id);
    $('measure').textContent=(window.PLATES?'Aperçu · ':'')+(Math.round(zoom/nativeWidth*1000)/10).toLocaleString('fr-FR')+' %';
    canvas.dataset.ready=String(!pending&&!requests.size&&!failures.size);
  }
  function status(){
    const p=hovering?at(ux(hovering.x),uy(hovering.y)):at(cx,cy);
    const title=p?p.m.title:interior?.title||data.title;
    const info=p?p.x+', '+p.y:outside.length+' extérieurs';
    const detail=p?terrain(p)+' · '+['à pied','obstacle','milieu aquatique'][kind(p)&3]:maps.size+' cartes';
    const key=title+info+detail;
    if(lastStatus===key)return;
    lastStatus=key;
    $('status').replaceChildren(el('b',title),el('span',info),el('span',detail));
  }
  function drawMini(){
    $('mini').hidden=!!interior||zoom<1.1||!panel.hidden;
    if($('mini').hidden)return;
    mc.clearRect(0,0,380,154);
    mc.fillStyle='#64988c';
    const w=380/world.w, h=154/world.h;
    for(const m of outside)mc.fillRect((m.x-world.x)*w,(m.y-world.y)*h,m.w*w,m.h*h);
    mc.strokeStyle='#fff0b7';mc.lineWidth=3;
    mc.strokeRect((ux(0)-world.x)*w,(uy(0)-world.y)*h,Math.max(4,W*w/zoom),Math.max(4,H*h/(zoom*ratio)));
  }

  // Navigation, annotations and search never inject text as HTML.
  function el(tag,text,cls){
    const node=document.createElement(tag);
    if(text!==undefined)node.textContent=text;
    if(cls)node.className=cls;
    return node;
  }
  function btn(label,fn,cls){
    const b=el('button',label,cls);
    b.onclick=fn;
    return b;
  }
  function row(title,sub,hint,fn){
    const r=btn('',fn,'row'), cell=el('span',title);
    if(sub)cell.append(el('small',sub));
    r.append(cell,el('em',hint));return r;
  }
  function actions(...nodes){
    const a=el('div',undefined,'actions');a.append(...nodes);return a;
  }
  function hidePanel(){panel.hidden=true;redraw();}
  function show(eyebrow,title,...nodes){
    hideResults();
    contents.replaceChildren(el('div',eyebrow,'overline'),el('h2',title),...nodes);
    panel.hidden=false;panel.scrollTop=0;redraw();
  }
  function inspect(p){
    activePoint=p;
    const {m,x,y}=p;
    const items=[el('div',terrain(p)+' · '+['Sol praticable','Obstacle fixe','Eau'][kind(p)&3],'coord')];
    for(const layer of planes){
      const value=reading(layer,p);
      if(value)items.push(el('div',layer.name+' · '+value,'coord'));
    }
    for(const [id,u,v,rule,detail,error] of issues){
      if(id===m.id&&x===u&&y===v)items.push(el('p',rule+' · '+detail,error?'issue error':'issue'));
    }
    const gates=m.doors.filter(([u,v])=>x===u&&y===v);
    for(const [,,id,u,v] of gates){
      const dest=maps.get(id);
      items.push(row(dest.title,'Arrivée en '+u+', '+v,'Entrer →',()=>go(dest,u,v,nativeWidth)));
    }
    const note=notes.find(n=>n.map===m.id&&x===n.x&&y===n.y);
    if(note)items.push(el('div',note.text,'note'));
    items.push(actions(btn('Centrer',()=>go(m,x,y,Math.max(28,zoom))),
      btn('Voir la carte',()=>go(m)),btn('Copier le lien',()=>share(p)),
      btn(note?'Modifier le repère':'Annoter',()=>edit(p,note),'primary')));
    if(m.doors.length){
      items.push(el('h3','Accès de cette carte'));
      const byId=new Map();
      for(const [u,v,id,tx,ty] of m.doors){
        if(!byId.has(id))byId.set(id,{u,v,tx,ty});
      }
      for(const [key,d] of byId){
        const dest=maps.get(key);
        items.push(row(dest.title,'Depuis '+d.u+', '+d.v,'→',()=>go(dest,d.tx,d.ty,nativeWidth)));
      }
    }
    if(!m.external)items.push(actions(btn('Retour au monde',()=>region('all'))));
    show(m.type+' · '+m.code,coord(p),...items);
  }
  const storage=data.project+'.atlas.pins.v1';
  let notes=[];
  function valid(n){
    const m=maps.get(n?.map);
    return m&&Number.isInteger(n.x)&&Number.isInteger(n.y)&&n.x>=0&&n.x<m.w&&
      n.y>=0&&n.y<m.h&&typeof n.text==='string'&&n.text.length<=1500;
  }
  try{
    notes=JSON.parse(localStorage.getItem(storage)||'[]').filter(valid);
  }catch{toast('Sauvegarde locale indisponible. Exportez vos repères avant de fermer.');}
  $('count').textContent=notes.length;
  function persist(){
    $('count').textContent=notes.length;
    try{localStorage.setItem(storage,JSON.stringify(notes));}
    catch{toast('Exportez vos repères pour les conserver.');}
    redraw();
  }
  function notePoint(n){return {m:maps.get(n.map),x:n.x,y:n.y};}
  function drawNotes(){
    for(const n of notes){
      const p=notePoint(n);
      if(interior?interior!==p.m:!p.m.external)continue;
      const x=X(p.m.x+p.x+.5), y=Y(p.m.y+p.y+.5);
      segment(x,y,x,y-15,'#152633',4);
      segment(x,y,x,y-15,'#ffb251',2);
      ctx.beginPath();ctx.arc(x,y-15,6,0,Math.PI*2);
      ctx.fillStyle='#ffae52';ctx.fill();ctx.strokeStyle='#401920';ctx.lineWidth=2;ctx.stroke();
    }
  }
  function edit(p,note){
    const field=el('textarea');
    field.placeholder='Décrire le raccord, la forme ou la couleur à revoir…';
    field.rows=5;field.maxLength=1500;field.value=note?.text||'';
    const save=()=>{
      if(!field.value.trim()){field.focus();return;}
      if(note)note.text=field.value.trim();
      else notes.push({map:p.m.id,x:p.x,y:p.y,text:field.value.trim()});
      persist();inspect(p);
    };
    const controls=actions(btn('Enregistrer',save,'primary'),btn('Annuler',()=>inspect(p)));
    if(note)controls.append(btn('Supprimer',()=>{
      if(!confirm('Supprimer ce repère ?'))return;
      notes=notes.filter(n=>n!==note);persist();inspect(p);
    },'danger'));
    show('Repère local',coord(p),field,controls,el('p','Les repères restent dans ce navigateur. Exportez-les pour les transmettre ou les retrouver sur un autre appareil.'));
    field.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key==='Enter')save();};
    field.focus();
  }
  function listPins(){
    const items=[el('p','Clic droit sur une case pour ajouter un repère. Sur écran tactile, touchez la case puis « Annoter ».')];
    items.push(actions(btn('Exporter le JSON',()=>{
      const a=el('a');
      a.href=URL.createObjectURL(new Blob([JSON.stringify(notes,null,2)],{type:'application/json'}));
      a.download=data.project+'-reperes.json';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);
    }),btn('Importer',()=>$('import').click())));
    for(const n of notes){
      const p=notePoint(n);
      items.push(row(coord(p),n.text,'→',()=>{go(p.m,p.x,p.y,nativeWidth);inspect(p);}));
    }
    show('Carnet local','Mes repères · '+notes.length,...items);
  }
  $('import').onchange=async e=>{
    const f=e.target.files[0];if(!f)return;
    try{
      const data=JSON.parse(await f.text());
      if(!Array.isArray(data)||!data.every(valid))throw new Error();
      const previous=notes.length;
      for(const n of data){
        const exists=notes.find(p=>p.x===n.x&&p.y===n.y&&p.map===n.map);
        if(!exists)notes.push({x:n.x,y:n.y,map:n.map,text:n.text});
      }
      toast((notes.length-previous)+' ajout(s). Les repères existants sont conservés.');
      persist(); listPins();
    }catch{toast('Fichier invalide. Choisissez un export JSON des repères.');}
    e.target.value='';
  };
  function help(){
    show('Mode d’emploi','Lire l’atlas',
      el('p',outside.length+' cartes extérieures, '+(maps.size-outside.length)+' cartes séparées. Les passages continus reprennent les décalages du jeu. Les espaces entre groupes sont schématiques. '+(data.note||'')),
      el('h3','Parcourir'),
      el('p','Glissez la carte ou utilisez les flèches. Zoomez à la molette, avec deux doigts ou avec + et −. La touche 1 affiche les pixels source. La touche 0 revient au monde.'),
      el('p','Tapez / pour rechercher un lieu, un numéro ou des coordonnées, par exemple « '+outside[0].title+' · 0, 0 ». Cliquez sur une case pour accéder à sa fiche. Échap ferme la fiche ou revient à la vue précédente.'),
      el('h3','Vérifier'),
      el('p','R affiche les limites et ouvre les '+joins.length+' passages. P affiche les portes. C colore les obstacles fixes et l’eau. Les scénarios, les personnages mobiles et les capacités de déplacement ne sont pas simulés. G affiche la grille et L les noms.'),
      el('p','D ouvre le diagnostic. N alterne jour et nuit. « Comparer » active le volet coulissant. Si un arbre paraît coupé, sélectionnez le passage puis « Caméra du jeu » pour le vérifier des deux côtés.'),
      el('p','Les liens pointent vers cet exemplaire de l’atlas. Pour un autre poste, partagez aussi le dossier et conservez la partie du lien qui commence par #.'),
      el('div',data.label+(data.before?' · Référence '+data.before:''),'summary'));
  }
  function showSeams(){
    const list=joins.map(j=>row(j.title,(j.dx+j.dy)+' case(s) de passage','↗ '+(j.i+1),()=>goEdge(j)));
    show('Contrôle des frontières','Raccords · '+joins.length,
      el('p','Les raccords roses méritent un contrôle visuel. Cliquez sur un trait ou choisissez un passage. Les touches [ et ] passent au raccord précédent ou suivant.'),...list);
  }
  function hideResults(){results.hidden=true;finder.blur();}
  function search(){
    const raw=finder.value.trim();
    const match=raw.match(/(?:^|[\s·(])(\d+)\s*[,;]\s*(\d+)\)?$/);
    const q=norm(match?raw.slice(0,match.index):raw);
    const here=at(cx,cy)?.m||activePoint?.m;
    const options=data.maps.filter(m=>q?m.search.some(t=>t.includes(q))||String(m.n)===q:
      match?m===here:!towns.size||towns.has(m.id));
    const rank=m=>m.search.includes(q)?0:String(m.n)===q?1:m.search[0].startsWith(q)?2:3;
    if(q)options.sort((a,b)=>rank(a)-rank(b)||a.title.length-b.title.length);
    cursor=0;results.replaceChildren();searchHits=[];
    const x=match&&Number(match[1]),y=match&&Number(match[2]);
    for(const m of options){
      if(match&&(x>=m.w||y>=m.h))continue;
      const hint=match?x+', '+y:m.w+' × '+m.h;
      searchHits.push(row(m.title,m.type+' · '+m.code+' · nº '+m.n,hint,
        ()=>match?go(m,x,y,nativeWidth):go(m)));
    }
    if(!match&&q){
      const pairs=joins.filter(j=>j.search.includes(q));
      if(pairs.length)searchHits.splice(Math.min(searchHits.length,6),0,
        ...pairs.map(j=>row(j.title,'Raccord','↗ '+(j.i+1),()=>goEdge(j))));
    }
    if(!searchHits.length)results.append(el('p',match?'Case hors carte ou lieu introuvable.':'Aucun lieu trouvé.'));
    else {searchHits[0].classList.add('chosen');results.append(...searchHits);}
    results.scrollTop=0;results.hidden=false;
  }
  finder.onfocus=search;finder.oninput=search;finder.onclick=search;
  finder.onkeydown=e=>{
    if(e.key==='Escape'){hideResults();e.stopPropagation();return;}
    if(!searchHits.length)return;
    if(e.key==='Enter'){e.preventDefault();searchHits[cursor].click();}
    if(['ArrowDown','ArrowUp'].includes(e.key)){
      e.preventDefault();searchHits[cursor].classList.remove('chosen');
      cursor=(cursor+(e.key==='ArrowDown'?1:-1)+searchHits.length)%searchHits.length;
      searchHits[cursor].classList.add('chosen');
      searchHits[cursor].scrollIntoView({block:'nearest'});
    }
  };
  document.addEventListener('pointerdown',e=>{if(!e.target.closest('#finder'))hideResults();});
  function setLayer(id,value){
    layers[id]=value;
    document.querySelector('[data-layer='+id+']').setAttribute('aria-pressed',String(value));
    updateLegend();
  }
  function updateLegend(){
    const entries=[];
    if(layers.edges)entries.push(['#ffd06a','Passages']);
    if(layers.edges&&flagged.length)entries.push(['#ff697d','Écart à examiner']);
    if(plane)for(const [name,color] of plane.colors)entries.push([color,name]);
    if(layers.doors)entries.push(['#45e8c1','Entrées et sorties']);
    if(layers.solid)entries.push(['#ef6e81','Obstacle fixe'],['#4baaff','Eau']);
    const legend=$('legend');legend.replaceChildren();
    for(const [color,title] of entries){
      const item=el('span',undefined,'legend'),swatch=el('i');
      swatch.style.background=color;item.append(swatch,title);legend.append(item);
    }
    if(plane)legend.append(btn(plane.name+' ×',()=>choose(null)));
    if(layers.edges)legend.append(btn('Parcourir →',showSeams));
    legend.hidden=!entries.length;
    redraw();
  }
  function toggle(id){
    setLayer(id,!layers[id]);
    if(id==='edges'&&layers[id])showSeams();
    else if(id==='edges'){focusEdge=null;hidePanel();}
    if(id==='grid'&&layers.grid&&zoom<6)changeZoom(14);
    if(id==='doors'&&layers.doors&&zoom<3)changeZoom(6);
  }
  function time(value){
    night=value;
    $('time').setAttribute('aria-pressed',String(value));
    $('time').innerHTML=icon(night?'moon':'sun')+'<b>'+(night?nightLabel:dayLabel)+'</b>';
    redraw();
  }
  function divider(){
    $('divider').style.left=(100*split)+'%';redraw();
  }
  function comparison(value){
    compare=value;
    $('split').setAttribute('aria-pressed',String(value));
    $('divider').hidden=$('compare').hidden=!value;
    const lights=$('mode').value==='lights';
    $('changes').hidden=lights;
    $('time').disabled=value&&lights;
    $('before').textContent=lights?dayLabel:'Avant · '+data.before;
    $('after').textContent=lights?nightLabel:'Après · '+data.label;
    if(compare)hidePanel();
    divider();
  }
  const updated=data.maps.filter(m=>m.previous&&m.previous.some((id,i)=>id!==m.images[i]));
  $('changes').textContent=updated.length+' carte'+(updated.length===1?'':'s');
  $('changes').onclick=()=>{
    show('Avant / Après','Cartes modifiées',
      el('p','Les vues de '+data.before+' et '+data.label+' diffèrent ici. Cliquez sur un lieu pour déplacer le volet de comparaison.'),
      ...updated.map(m=>row(m.title,m.type+' · '+m.code,'→',()=>{
        go(m);split=.5;divider();
      })));
  };
  if(!data.before)$('mode').querySelector('[value=versions]').remove();
  $('mode').onchange=()=>comparison(true);
  $('split').onclick=()=>comparison(!compare);
  $('stop').onclick=()=>comparison(false);
  $('handle').onpointerdown=e=>$('handle').setPointerCapture(e.pointerId);
  $('handle').onpointermove=e=>{
    if($('handle').hasPointerCapture(e.pointerId)){split=clamp(point(e).x/W,.04,.96);divider();}
  };
  $('handle').onkeydown=e=>{
    if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
      e.preventDefault();e.stopPropagation();split=clamp(split+(e.key==='ArrowLeft'?-.02:.02),.04,.96);divider();
    }
  };
  $('time').onclick=()=>time(!night);
  $('close').onclick=hidePanel;$('help').onclick=help;
  $('pins').onclick=listPins;
  $('all').onclick=()=>region('all');
  $('brand').onclick=()=>region('all');$('back').onclick=back;
  $('plus').onclick=()=>changeZoom(zoom*1.6);$('minus').onclick=()=>changeZoom(zoom/1.6);
  $('native').onclick=()=>changeZoom(nativeWidth);
  document.querySelectorAll('[data-layer]').forEach(b=>b.onclick=()=>toggle(b.dataset.layer));


  // A fragment is enough to reconstruct the view on another local copy.
  async function share(p){
    const params=new URLSearchParams();
    if(p){params.set('map',p.m.id);params.set('x',p.x);params.set('y',p.y);}
    else {
      params.set('map',interior?.id||'world');
      params.set('cx',cx.toFixed(3));params.set('cy',cy.toFixed(3));
    }
    params.set('z',(p?Math.max(28,zoom):zoom).toFixed(3));
    if(plane)params.set('review',plane.name);
    if(focusEdge&&!p)params.set('edge',focusEdge.i+1);
    if(night)params.set('hour',data.hours[1]);
    params.set('layers',Object.keys(layers).filter(k=>layers[k]).join(','));
    if(compare){params.set('mode',$('mode').value);params.set('split',split.toFixed(3));}
    const link=location.href.split('#')[0]+'#'+params;
    try{
      await navigator.clipboard.writeText(link);
      toast('Lien copié');
    }catch{
      const input=el('input');input.value=link;input.readOnly=true;
      show('Partage','Lien vers la vue',input,el('p','Copiez ce lien ou utilisez la partie à partir de # sur un autre exemplaire de l’atlas.'));
      input.focus();input.select();
    }
  }
  $('share').onclick=()=>share(null);
  function openLink(){
    const args=new URLSearchParams(location.hash.slice(1));
    if(!args.has('map'))return;
    const m=maps.get(args.get('map')), z=clamp(Number(args.get('z'))||nativeWidth,.12,160);
    if(!m&&args.get('map')!=='world')return;
    if(m&&args.has('x')&&args.has('y')){
      const x=+args.get('x'),y=+args.get('y');
      if(!Number.isInteger(x)||!Number.isInteger(y)||x<0||y<0||x>=m.w||y>=m.h)return;
      go(m,x,y,z,false);
    }else if(args.has('cx')&&args.has('cy')){
      const x=Number(args.get('cx')), y=Number(args.get('cy'));
      if(!Number.isFinite(x+y))return;
      cx=x;cy=y;zoom=z;interior=m&&!m.external?m:null;
      activePoint=activeRegion=focusEdge=null;
    }else if(m)go(m,undefined,undefined,z,false);
    choose(planes.find(layer=>layer.name===args.get('review'))||null);
    if(args.has('layers')){
      const keys=args.get('layers').split(',');
      for(const id of Object.keys(layers))setLayer(id,keys.includes(id));
    }
    if(layers.edges&&args.has('edge'))focusEdge=joins[Number(args.get('edge'))-1]||null;
    time(args.get('hour')===String(data.hours[1]));
    const mode=args.get('mode');
    if(mode==='lights'||mode==='versions'&&data.before){
      $('mode').value=mode;split=clamp(+args.get('split')||.5,.04,.96);comparison(true);
    }else comparison(false);
    redraw();
  }
  window.addEventListener('hashchange',openLink);
  function select(pt,annotate=false){
    for(const n of notes){
      const p=notePoint(n);
      if(interior?interior!==p.m:!p.m.external)continue;
      if(Math.hypot(X(p.m.x+p.x+.5)-pt.x,Y(p.m.y+p.y+.5)-15-pt.y)<10){
        if(!annotate){go(p.m,p.x,p.y,Math.max(28,zoom));inspect(p);return;}
      }
    }
    if(!interior&&layers.edges&&!annotate){
      const j=joins.find(j=>{
        const l=X(j.x),r=X(j.x+j.dx),t=Y(j.y),b=Y(j.y+j.dy);
        return Math.hypot(pt.x-clamp(pt.x,l,r),pt.y-clamp(pt.y,t,b))<8;
      });
      if(j){goEdge(j);return;}
    }
    const p=at(ux(pt.x),uy(pt.y));
    if(!p){activePoint=null;hidePanel();return;}
    if(annotate){
      activePoint=p;
      edit(p,notes.find(n=>n.map===p.m.id&&n.x===p.x&&n.y===p.y));
      return;
    }
    if(zoom<5){go(p.m);return;}
    const gates=p.m.doors.filter(([x,y])=>x===p.x&&y===p.y);
    if(layers.doors&&gates.length===1){
      const [,,key,x,y]=gates[0];
      go(maps.get(key),x,y,Math.max(26,zoom));
    }else inspect(p);
  }
  const contacts=new Map();
  function pair(){
    const [a,b]=contacts.values();
    return {x:(a.x+b.x)/2,y:(a.y+b.y)/2,d:Math.max(1,Math.hypot(a.x-b.x,a.y-b.y))};
  }
  canvas.oncontextmenu=e=>{e.preventDefault();select(point(e),true);};
  canvas.onpointerdown=e=>{
    if(e.button!==0)return;
    canvas.setPointerCapture(e.pointerId);
    const p=point(e);contacts.set(e.pointerId,p);
    if(contacts.size===1)drag={p,cx,cy,moved:false};
    if(contacts.size===2)drag={p:pair(),cx,cy,zoom,moved:true};
    canvas.classList.add('drag');
  };
  canvas.onpointermove=e=>{
    const p=point(e);
    hovering=p;status();
    if(!contacts.has(e.pointerId)||!drag)return;
    contacts.set(e.pointerId,p);
    if(contacts.size>=2){
      const q=pair();
      zoom=clamp(drag.zoom*q.d/drag.p.d,.12,160);
      cx=drag.cx+(drag.p.x-W/2)/drag.zoom-(q.x-W/2)/zoom;
      cy=drag.cy+(drag.p.y-H/2)/(drag.zoom*ratio)-(q.y-H/2)/(zoom*ratio);
    }else{
      const dx=p.x-drag.p.x,dy=p.y-drag.p.y;
      if(!drag.moved&&Math.hypot(dx,dy)<4)return;
      drag.moved=true;
      cx=drag.cx-dx/zoom;cy=drag.cy-dy/(zoom*ratio);
    }
    activeRegion=null;redraw();
  };
  canvas.onpointerup=canvas.onpointercancel=e=>{
    if(!contacts.delete(e.pointerId))return;
    if(contacts.size===1)drag={p:contacts.values().next().value,cx,cy,moved:true};
    else if(!contacts.size){
      if(drag&&!drag.moved&&e.type==='pointerup')select(point(e));
      drag=null;canvas.classList.remove('drag');
    }
  };
  canvas.onpointerleave=()=>{hovering=null;status();};
  canvas.addEventListener('wheel',e=>{
    e.preventDefault();const p=point(e);
    const amount=e.deltaY*(e.deltaMode===1?16:e.deltaMode===2?H:1);
    changeZoom(zoom*Math.exp(-clamp(amount,-250,250)*.0026),p.x,p.y);
  },{passive:false});
  mini.onpointerdown=e=>{mini.setPointerCapture(e.pointerId);mini.onpointermove(e);};
  mini.onpointermove=e=>{
    if(!mini.hasPointerCapture(e.pointerId))return;
    const r=mini.getBoundingClientRect();
    cx=world.x+world.w*clamp((e.clientX-r.left)/r.width,0,1);
    cy=world.y+world.h*clamp((e.clientY-r.top)/r.height,0,1);
    activeRegion=null;redraw();
  };
  document.addEventListener('keydown',e=>{
    if(camera.open){
      if(e.key==='ArrowRight')showEdge(focusEdge.i+1);
      if(e.key==='ArrowLeft')showEdge(focusEdge.i-1);
      if(e.key.toLowerCase()==='n')$('edgeTime').click();
      return;
    }
    if(e.key==='Escape'){
      if(!results.hidden)hideResults();
      else if(!panel.hidden)hidePanel();
      else if(compare)comparison(false);
      else if(trail.length)back();
      else region('all',false);
      return;
    }
    if(e.ctrlKey||e.metaKey||e.altKey||/INPUT|TEXTAREA|SELECT/.test(e.target.tagName))return;
    const key=e.key.toLowerCase();
    const layer={p:'doors',l:'labels',c:'solid',r:'edges',g:'grid'}[key];
    if(layer){toggle(layer);return;}
    switch(key){
      case '/':e.preventDefault();finder.focus();finder.select();return;
      case '?':help();return;
      case 'd':if(!reviewBtn.hidden)showReview();return;
      case 'n':if(!$('time').disabled)time(!night);return;
      case '0':region('all');return;
      case '1':changeZoom(nativeWidth);return;
      case '+':case '=':changeZoom(zoom*1.6);return;
      case '-':changeZoom(zoom/1.6);return;
      case ']':case '[':{
        if(!joins.length)return;
        const step=key===']'?1:-1;
        goEdge(joins[((focusEdge?.i??(step===1?-1:0))+step+joins.length)%joins.length]);return;
      }
      case 'arrowup':cy-=100/(zoom*ratio);break;
      case 'arrowdown':cy+=100/(zoom*ratio);break;
      case 'arrowleft':cx-=100/zoom;break;
      case 'arrowright':cx+=100/zoom;break;
      default:return;
    }
    e.preventDefault();activeRegion=null;redraw();
  });
  window.addEventListener('resize',resize);
  time(false);resize();openLink();
})();
