import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url));
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
const {chromium}=require("playwright"),sharp=require("sharp");
const manifest=JSON.parse(await fs.readFile(path.join(here,"figures.json"),"utf8"));
const xml=await fs.readFile(path.join(here,manifest.filename),"utf8");
const sha=s=>createHash("sha256").update(s).digest("hex");
if(sha(xml)!==manifest.drawio_sha256)throw Error("Figure source changed; rebuild or reconcile first.");
const viewer=process.env.DIAGRAMS_VIEWER_SCRIPT;
if(!viewer)throw Error("Set DIAGRAMS_VIEWER_SCRIPT to a local official diagrams.net viewer bundle.");
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_EXECUTABLE});
const results=[],errors=[];
try{
  const context=await browser.newContext({viewport:{width:1200,height:340},deviceScaleFactor:2});
  await context.setOffline(true);
  const page=await context.newPage();
  page.on("pageerror",e=>errors.push(String(e)));
  await page.setContent('<html><head><style>html,body{margin:0;background:white}#graph{position:absolute;inset:0;width:1200px;height:340px;overflow:hidden}</style></head><body><div id="graph"></div></body></html>');
  await page.addScriptTag({path:viewer});
  const count=await page.evaluate(xml=>{
    const d=new DOMParser().parseFromString(xml,"text/xml");
    if(d.querySelector("parsererror"))throw Error("Invalid diagram XML");
    window.models=[...d.querySelectorAll("diagram")].map(d=>({name:d.getAttribute("name"),model:d.firstElementChild.outerHTML}));
    return models.length;
  },xml);
  if(count!==manifest.pages.length)throw Error("Figure count differs from manifest");
  const directory=path.join(here,"figures");await fs.mkdir(directory,{recursive:true});
  for(let i=0;i<count;i++){
    const result=await page.evaluate(async n=>{
      window.currentFigureGraph?.destroy();const host=document.getElementById("graph");host.innerHTML="";
      const graph=new Graph(host);window.currentFigureGraph=graph;graph.setEnabled(false);
      const doc=mxUtils.parseXml(window.models[n].model);
      new mxCodec(doc).decode(doc.documentElement,graph.getModel());graph.refresh();
      const cells=Object.values(graph.getModel().cells),edges=cells.filter(c=>c.edge),overflows=[],moveFailures=[],icons=[];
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
        const s=c.vertex?graph.view.getState(c):null;if(!s)continue;
        const b=s.text?.boundingBox;
        if(c.value&&b){
          if(b.x<0||b.y<0||b.x+b.width>1200||b.y+b.height>340)overflows.push(c.id);
          if(c.parent?.vertex){const a=graph.view.getState(c.parent);if(b.x<a.x-2||b.y<a.y-2||b.x+b.width>a.x+a.width+2||b.y+b.height>a.y+a.height+2)overflows.push(c.id);}
          labels.push({id:c.id,x:b.x,y:b.y,w:b.width,h:b.height});
        }
        if(s.style.image){
          if(!s.style.image.startsWith("data:image/svg+xml,"))throw Error("Non-embedded icon");
          await new Promise((resolve,reject)=>{const im=new Image();im.onload=resolve;im.onerror=reject;im.src=s.style.image;});
          icons.push({id:c.id,x:s.x,y:s.y,w:s.width,h:s.height});
        }
      }
      const textCollisions=[];
      for(let a=0;a<labels.length;a++)for(let b=a+1;b<labels.length;b++){
        const x=labels[a],y=labels[b];
        if(Math.min(x.x+x.w,y.x+y.w)-Math.max(x.x,y.x)>2&&Math.min(x.y+x.h,y.y+y.h)-Math.max(x.y,y.y)>2)textCollisions.push(`${x.id}/${y.id}`);
      }
      const edgeLabelCollisions=[];
      for(const label of labels.filter(l=>l.id==="async"||l.id==="outputs"||l.id.startsWith("route-"))){
        for(const edge of edges){
          const points=graph.view.getState(edge).absolutePoints;
          for(let j=1;j<points.length;j++){
            const a=points[j-1],b=points[j];
            if((Math.abs(a.y-b.y)<.1&&a.y>label.y&&a.y<label.y+label.h&&Math.min(a.x,b.x)<label.x+label.w&&Math.max(a.x,b.x)>label.x)||
               (Math.abs(a.x-b.x)<.1&&a.x>label.x&&a.x<label.x+label.w&&Math.min(a.y,b.y)<label.y+label.h&&Math.max(a.y,b.y)>label.y))edgeLabelCollisions.push(`${label.id}/${edge.id}`);
          }
        }
      }
      await document.fonts.ready;await new Promise(requestAnimationFrame);
      return {name:window.models[n].name,edges:edges.length,overflows,moveFailures,textCollisions,edgeLabelCollisions,icons};
    },i);
    if(result.overflows.length||result.moveFailures.length||result.textCollisions.length||result.edgeLabelCollisions.length)throw Error(JSON.stringify(result));
    const filename=manifest.pages[i].id+".png",file=path.join(directory,filename);
    await page.screenshot({path:file});
    for(const rect of result.icons){
      const stats=await sharp(file).extract({left:Math.round(rect.x*2),top:Math.round(rect.y*2),width:Math.round(rect.w*2),height:Math.round(rect.h*2)}).stats();
      if(Math.max(...stats.channels.slice(0,3).map(c=>c.stdev))<15)throw Error(`Blank icon: ${result.name}/${rect.id}`);
    }
    result.file=filename;result.sha256=sha(await fs.readFile(file));results.push(result);
    console.log(`PASS ${manifest.pages[i].id}: native render, ${result.edges} bound edges, ${result.icons.length} icons`);
  }
  if(errors.length)throw Error(errors.join("\n"));
  await fs.writeFile(path.join(here,"figure-validation.json"),JSON.stringify({reviewed_on:"2026-12-17",drawio_sha256:sha(xml),engine_sha256:sha(await fs.readFile(viewer)),offline:true,dimensions:[2400,680],pages:results,errors},null,2)+"\n");
}finally{await browser.close();}
