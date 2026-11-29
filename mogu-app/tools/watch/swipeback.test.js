const fs=require('fs'),path=require('path'),http=require('http'),puppeteer=require('puppeteer-core');
const DIST='/home/claude/work/watch/dist',PORT=54340;
const T={'.js':'text/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml','.png':'image/png','.woff2':'font/woff2','.json':'application/json','.map':'application/json'};
const sleep=m=>new Promise(r=>setTimeout(r,m));
(async()=>{
  const srv=http.createServer((q,s)=>{let f=path.join(DIST,decodeURIComponent(new URL(q.url,'http://x').pathname));
    if(!fs.existsSync(f)||fs.statSync(f).isDirectory())f=path.join(DIST,'index.html');
    s.writeHead(200,{'content-type':T[path.extname(f)]||'application/octet-stream'});fs.createReadStream(f).pipe(s);});
  await new Promise(r=>srv.listen(PORT,'127.0.0.1',r));
  const br=await puppeteer.launch({executablePath:'/usr/bin/google-chrome',headless:'new',args:['--no-sandbox','--disable-gpu']});
  const pg=await br.newPage();
  const errs=[]; pg.on('pageerror',e=>errs.push(String(e).slice(0,140)));
  await pg.setViewport({width:393,height:852,deviceScaleFactor:2,isMobile:true,hasTouch:true});
  await pg.goto(`http://127.0.0.1:${PORT}/`,{waitUntil:'networkidle2'});await sleep(2200);
  await pg.evaluate(()=>{const b=[...document.querySelectorAll('button')].find(x=>(x.textContent||'').trim()==='はじめる');if(b)b.click();});
  await sleep(800);
  const tap=w=>pg.evaluate(t=>{const n=x=>(x||'').replace(/\s+/g,'');
    const h=[...document.querySelectorAll('button,[role="button"],a[href]')].find(b=>n(b.textContent).includes(n(t))||n(b.getAttribute('aria-label')).includes(n(t)));
    if(!h)return false;h.click();return true;},w);
  const isOpen=()=>pg.evaluate(()=>!!document.querySelector('[role="dialog"][aria-modal="true"]'));
  const openDetail=async()=>{
    await tap('ホーム'); await sleep(600); await tap('保存'); await sleep(1500);
    // 保存の一覧の1件目を開く
    await pg.mouse.click(196, 520);
    const ok = 'カードの写真をタップ';
    await sleep(1400);
    return ok;
  };
  const drag=async(x0,y0,dx,dy,steps=12)=>{
    await pg.touchscreen.touchStart(x0,y0);
    for(let i=1;i<=steps;i++){ await pg.touchscreen.touchMove(x0+dx*i/steps,y0+dy*i/steps); await sleep(16); }
    await pg.touchscreen.touchEnd(); await sleep(600);
  };
  const rootX=()=>pg.evaluate(()=>{const d=document.querySelector('[role="dialog"][aria-modal="true"]');return d?d.style.transform||'(なし)':'(閉じている)';});

  console.log('開いたお店:', await openDetail(), '／詳細が開いた:', await isOpen());
  await pg.screenshot({path:'/home/claude/work/watch/sb_0_open.png'});

  // ① 少しだけ右へ（30%未満）→ 閉じない
  await drag(150,700,60,0);
  console.log('① 少しだけ右へ → 開いたまま:', await isOpen());

  // ② 縦にスクロール → 閉じない
  await drag(200,750,0,-250);
  console.log('② 縦に動かす → 開いたまま:', await isOpen());

  // ③ 写真より下で、右へ大きく → 閉じる
  //   途中の様子も撮る
  await pg.touchscreen.touchStart(120,700);
  for(let i=1;i<=8;i++){ await pg.touchscreen.touchMove(120+i*20,700); await sleep(16); }
  console.log('   動かしている最中:', await rootX());
  await pg.screenshot({path:'/home/claude/work/watch/sb_1_dragging.png'});
  for(let i=9;i<=12;i++){ await pg.touchscreen.touchMove(120+i*20,700); await sleep(16); }
  await pg.touchscreen.touchEnd(); await sleep(700);
  console.log('③ 右へ大きく → 閉じた:', !(await isOpen()));

  await pg.screenshot({path:'/home/claude/work/watch/sb_2_after_close.png'});
  console.log('   閉じたあとの画面:', (await pg.evaluate(()=>document.body.innerText)).replace(/\s+/g,' ').slice(0,90));
  // ④ もう一度開いて、写真の上を左へ（2枚目へ）→ そのあと写真の上で右へ → 写真が戻るだけで閉じない
  await pg.mouse.click(196, 520); await sleep(1400);
  console.log('   もう一度開けた？', await isOpen());
  const nPhotos=await pg.evaluate(()=>document.querySelectorAll('[role="dialog"] [role="img"]').length);
  console.log('   このお店の写真の枚数:', nPhotos);
  const dotIdx=()=>pg.evaluate(()=>{const d=document.querySelector('[role="dialog"] [aria-label^="写真 "]');return d?d.getAttribute('aria-label'):'(点なし)';});
  await drag(300,250,-150,0);
  const t1=await dotIdx();
  await drag(100,250,150,0);
  const t2=await dotIdx();
  console.log('④ 写真2枚目へ:', t1, '→ 右へ:', t2, '／開いたまま:', await isOpen());
  // ⑤ 1枚目の写真の上で右へ → 閉じる
  await drag(100,250,250,0);
  console.log('⑤ 1枚目の写真の上で右へ → 閉じた:', !(await isOpen()));
  console.log('JSエラー:', errs.length, errs.slice(0,2));
  await br.close();srv.close();
})();
