import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url)),root=path.resolve(here,"../..");
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
const {chromium}=require("playwright"),sharp=require("sharp");
const evidence=JSON.parse(await fs.readFile(path.join(here,"evidence.json"),"utf8"));
const input=await fs.readFile(path.join(root,evidence.filename),"utf8");
const sha=x=>createHash("sha256").update(x).digest("hex");
if(sha(input)!==evidence.sha256)throw Error("Draw.io changed; reconcile build evidence before validation.");
const viewer=process.env.DIAGRAMS_VIEWER_SCRIPT;
if(!viewer)throw Error("Set DIAGRAMS_VIEWER_SCRIPT to the official local viewer-static.min.js.");
const preview=process.env.PREVIEW_DIR??"/private/tmp/compeer-pattern-architecture";
const [W,H]=evidence.page_size,results=[],errors=[];
const browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_EXECUTABLE?{executablePath:process.env.CHROMIUM_EXECUTABLE}:{})});
try{
  const context=await browser.newContext({viewport:{width:W,height:H},deviceScaleFactor:1});
  await context.setOffline(true);
  const bootstrap=await context.newPage();
  const models=await bootstrap.evaluate(xml=>{
    const doc=new DOMParser().parseFromString(xml,"text/xml");
    if(doc.querySelector("parsererror"))throw Error("Invalid XML");
    return [...doc.querySelectorAll("diagram")].map(d=>({name:d.getAttribute("name"),model:d.firstElementChild.outerHTML}));
  },input);
  await bootstrap.close();const count=models.length;
  if(count!==6)throw Error(`Expected six pages, found ${count}`);
  await fs.mkdir(preview,{recursive:true});
  for(let n=0;n<count;n++){
    const page=await context.newPage();page.on("pageerror",e=>errors.push(String(e)));
    await page.setContent(`<!doctype html><html><head><style>html,body{margin:0;background:#fff}#graph{width:${W}px;height:${H}px;overflow:hidden}</style></head><body><div id="graph"></div></body></html>`);
    await page.addScriptTag({path:viewer});
    const result=await page.evaluate(async({model,W,H})=>{
      const host=document.getElementById("graph"),graph=new Graph(host);graph.setEnabled(false);
      const doc=mxUtils.parseXml(model.model);
      new mxCodec(doc).decode(doc.documentElement,graph.getModel());graph.refresh();
      const cells=Object.values(graph.getModel().cells),edges=cells.filter(c=>c.edge);
      const moveFailures=[],overflows=[],paddingFailures=[],textCollisions=[],edgeTextCollisions=[],imageFailures=[],missingText=[];
      for(const e of edges){
        if(!e.source||!e.target){moveFailures.push(e.id);continue;}
        const before=graph.view.getState(e).absolutePoints.at(-1).x;
        graph.moveCells([e.target],10,0);
        const after=graph.view.getState(e).absolutePoints.at(-1).x;
        if(Math.abs(after-before)<1)moveFailures.push(e.id);
        graph.moveCells([e.target],-10,0);
      }
      const labels=[];
      for(const c of cells){
        if(!c.vertex||!c.value)continue;
        const s=graph.view.getState(c),b=s?.text?.boundingBox;
        if(!b||!s.text.node?.isConnected){missingText.push(c.id);continue;}
        labels.push({id:c.id,b});
        if(b.x<0||b.y<0||b.x+b.width>W||b.y+b.height>H)overflows.push(c.id);
        if(c.parent?.vertex){const a=graph.view.getState(c.parent);
          if(b.x<a.x-2||b.y<a.y-2||b.x+b.width>a.x+a.width+2||b.y+b.height>a.y+a.height+2)overflows.push(c.id);
          if(c.id.endsWith("-body")&&a.y+a.height-b.y-b.height<8)paddingFailures.push(c.id);
        }
        for(const e of edges){const points=graph.view.getState(e).absolutePoints;
          for(let j=1;j<points.length;j++){
            const a=points[j-1],z=points[j],l=b.x-1,r=b.x+b.width+1,t=b.y-1,u=b.y+b.height+1;
            if((Math.abs(a.y-z.y)<.1&&a.y>t&&a.y<u&&Math.min(a.x,z.x)<r&&Math.max(a.x,z.x)>l)||
              (Math.abs(a.x-z.x)<.1&&a.x>l&&a.x<r&&Math.min(a.y,z.y)<u&&Math.max(a.y,z.y)>t))edgeTextCollisions.push(`${c.id}/${e.id}`);
          }
        }
      }
      for(let i=0;i<labels.length;i++)for(let j=i+1;j<labels.length;j++){
        const a=labels[i],z=labels[j];
        if(Math.min(a.b.x+a.b.width,z.b.x+z.b.width)-Math.max(a.b.x,z.b.x)>2&&
          Math.min(a.b.y+a.b.height,z.b.y+z.b.height)-Math.max(a.b.y,z.b.y)>2)textCollisions.push(`${a.id}/${z.id}`);
      }
      const imageCells=cells.filter(c=>c.vertex&&graph.view.getState(c)?.style?.image);
      for(const c of imageCells){const src=graph.view.getState(c).style.image;
        if(!src.startsWith("data:image/svg+xml,"))imageFailures.push(c.id);
        await new Promise(resolve=>{const img=new Image();img.onload=()=>{if(!img.naturalWidth)imageFailures.push(c.id);resolve();};img.onerror=()=>{imageFailures.push(c.id);resolve();};img.src=src;});
      }
      await document.fonts.ready;await new Promise(requestAnimationFrame);
      return {name:model.name,cells:cells.length,edges:edges.length,moveFailures,overflows,paddingFailures,textCollisions,edgeTextCollisions,imageFailures,missingText,
        links:cells.filter(c=>graph.getLinkForCell(c)).map(c=>({id:c.id,url:graph.getLinkForCell(c)})),
        icons:imageCells.map(c=>{const s=graph.view.getState(c);return {id:c.id,x:Math.round(s.x),y:Math.round(s.y),width:Math.round(s.width),height:Math.round(s.height)};})};
    },{model:models[n],W,H});
    const png=path.join(preview,`page-${String(n+1).padStart(2,"0")}.png`);
    await page.screenshot({path:png});
    result.png_sha256=sha(await fs.readFile(png));
    for(const box of result.icons){
      const stats=await sharp(png).extract({left:box.x,top:box.y,width:box.width,height:box.height}).stats();
      if(Math.max(...stats.channels.slice(0,3).map(c=>c.stdev))<15)result.imageFailures.push(box.id+": blank pixels");
    }
    results.push(result);
    const failed=["moveFailures","overflows","paddingFailures","textCollisions","edgeTextCollisions","imageFailures","missingText"].filter(k=>result[k].length);
    console.log(JSON.stringify({page:n+1,edges:result.edges,icons:result.icons.length,failures:Object.fromEntries(failed.map(k=>[k,result[k]]))}));
    await page.close();
  }
  const failures=results.flatMap(r=>["moveFailures","overflows","paddingFailures","textCollisions","edgeTextCollisions","imageFailures","missingText"].flatMap(k=>r[k].map(x=>`${r.name}/${k}: ${x}`)));
  await fs.writeFile(path.join(here,"validation.json"),JSON.stringify({reviewed_on:"2026-12-17",diagram_sha256:sha(input),word_sha256:evidence.aligned_word.sha256,
    engine:"Official diagrams.net engine, offline browser, embedded SVG assets; no diagram upload",engine_sha256:sha(await fs.readFile(viewer)),
    page_size:[W,H],pages:results,errors:[...errors,...failures],limits:"Native engine render and static checks; not a desktop save roundtrip or Azure deployment test."},null,2)+"\n");
  if(errors.length||failures.length)throw Error([...errors,...failures].join("\n"));
}finally{await browser.close();}
