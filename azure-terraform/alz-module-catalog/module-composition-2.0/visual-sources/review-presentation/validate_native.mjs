import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url)),root=path.resolve(here,"../..");
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
const {chromium}=require("playwright"),sharp=require("sharp");
const viewer=process.env.DIAGRAMS_VIEWER_SCRIPT;
if(!viewer)throw new Error("Set DIAGRAMS_VIEWER_SCRIPT to the local official viewer-static.min.js");
const preview=process.env.PREVIEW_DIR??"/private/tmp/compeer-architecture-review";
const input=await fs.readFile(path.join(root,"Compeer-Module-2.0-Architecture-Review.drawio"),"utf8");
const hash=value=>createHash("sha256").update(value).digest("hex");
const browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_EXECUTABLE?{executablePath:process.env.CHROMIUM_EXECUTABLE}:{})});
const results=[],errors=[];
try {
  const context=await browser.newContext({viewport:{width:2000,height:1125},deviceScaleFactor:1});
  await context.setOffline(true);
  const page=await context.newPage();
  page.on("pageerror",e=>errors.push(String(e)));
  await page.setContent('<!doctype html><html><head><style>html,body{margin:0;background:white}#graph{position:absolute;left:0;top:0;width:2000px;height:1125px;overflow:hidden}</style></head><body><div id="graph"></div></body></html>');
  await page.addScriptTag({path:viewer});
  const count=await page.evaluate(xml=>{
    const parsed=new DOMParser().parseFromString(xml,"text/xml");
    if(parsed.querySelector("parsererror"))throw new Error("Invalid XML");
    window.models=[...parsed.querySelectorAll("diagram")].map(d=>({name:d.getAttribute("name"),model:d.firstElementChild.outerHTML}));
    return window.models.length;
  },input);
  if(count!==10)throw new Error(`Expected 10 pages, got ${count}`);
  await fs.mkdir(preview,{recursive:true});
  for(let n=0;n<count;n++) {
    const result=await page.evaluate(async n=>{
      window.currentGraph?.destroy();
      const host=document.getElementById("graph");host.innerHTML="";
      const graph=new Graph(host);window.currentGraph=graph;graph.setEnabled(false);
      const doc=mxUtils.parseXml(window.models[n].model);
      new mxCodec(doc).decode(doc.documentElement,graph.getModel());graph.refresh();
      const cells=Object.values(graph.getModel().cells),edges=cells.filter(c=>c.edge);
      const moveFailures=[];
      for(const e of edges) {
        if(!e.target||!e.source){moveFailures.push(e.id);continue;}
        const before=graph.view.getState(e).absolutePoints.at(-1).x;
        graph.moveCells([e.target],10,0);
        const after=graph.view.getState(e).absolutePoints.at(-1).x;
        if(Math.abs(after-before)<1)moveFailures.push(e.id);
        graph.moveCells([e.target],-10,0);
      }
      const overflows=[],paddingFailures=[],edgeLabelCollisions=[];
      for(const c of cells) {
        if(!c.vertex||!c.value)continue;
        const state=graph.view.getState(c),b=state?.text?.boundingBox;
        if(!b)continue;
        if(b.x<0||b.y<0||b.x+b.width>2000||b.y+b.height>1125)overflows.push(c.id);
        if(c.parent?.vertex){
          const a=graph.view.getState(c.parent);
          if(b.x<a.x-2||b.y<a.y-2||b.x+b.width>a.x+a.width+2||b.y+b.height>a.y+a.height+2)overflows.push(c.id);
          if(c.id.endsWith("-body")&&a.y+a.height-b.y-b.height<8)paddingFailures.push(c.id);
        }
        if(c.id.endsWith("-label"))for(const e of edges){
          const points=graph.view.getState(e).absolutePoints;
          for(let i=1;i<points.length;i++){
            const a=points[i-1],z=points[i],l=b.x-1,r=b.x+b.width+1,t=b.y-1,u=b.y+b.height+1;
            if((Math.abs(a.y-z.y)<0.1&&a.y>t&&a.y<u&&Math.min(a.x,z.x)<r&&Math.max(a.x,z.x)>l)||
               (Math.abs(a.x-z.x)<0.1&&a.x>l&&a.x<r&&Math.min(a.y,z.y)<u&&Math.max(a.y,z.y)>t))edgeLabelCollisions.push(`${c.id}/${e.id}`);
          }
        }
      }
      const imageCells=cells.filter(c=>c.vertex&&graph.view.getState(c)?.style?.image);
      const imageFailures=[];
      for(const c of imageCells) {
        const src=graph.view.getState(c).style.image;
        if(!src.startsWith("data:image/svg+xml,"))imageFailures.push(`${c.id}: not embedded`);
        await new Promise(resolve=>{const img=new Image();img.onload=()=>{if(!img.naturalWidth)imageFailures.push(c.id);resolve();};img.onerror=()=>{imageFailures.push(c.id);resolve();};img.src=src;});
      }
      await document.fonts.ready;await new Promise(requestAnimationFrame);
      return {name:window.models[n].name,cells:cells.length,edges:edges.length,
        unbound_edges:edges.filter(c=>!c.source||!c.target).length,connector_move_failures:moveFailures,
        label_overflows:overflows,body_padding_failures:paddingFailures,edge_label_collisions:edgeLabelCollisions,
        links:cells.filter(c=>graph.getLinkForCell(c)).map(c=>({id:c.id,url:graph.getLinkForCell(c)})),
        rendered_svg:host.querySelectorAll("svg").length===1,
        image_failures:imageFailures,icons:imageCells.map(c=>{const s=graph.view.getState(c);return {id:c.id,x:Math.round(s.x),y:Math.round(s.y),width:Math.round(s.width),height:Math.round(s.height)};})};
    },n);
    if(result.unbound_edges||result.connector_move_failures.length||result.label_overflows.length||result.body_padding_failures.length||result.edge_label_collisions.length||result.image_failures.length||!result.rendered_svg)throw new Error(JSON.stringify(result));
    const file=path.join(preview,`page-${String(n+1).padStart(2,"0")}.png`);
    await page.screenshot({path:file});
    for(const rect of result.icons) {
      const stats=await sharp(file).extract({left:rect.x,top:rect.y,width:rect.width,height:rect.height}).stats();
      if(Math.max(...stats.channels.slice(0,3).map(c=>c.stdev))<15)throw new Error(`Blank icon ${result.name}/${rect.id}`);
    }
    results.push(result);
    console.log(`PASS ${result.name}: ${result.edges} bound edges, ${result.icons.length} offline icons, no text overflow`);
  }
  if(errors.length)throw new Error(errors.join("\n"));
  await fs.writeFile(path.join(here,"validation.json"),JSON.stringify({reviewed_on:"2026-12-16",diagram_sha256:hash(input),
    engine:"Official diagrams.net graph engine, local viewer-static.min.js, offline browser; no diagram upload",
    engine_sha256:hash(await fs.readFile(viewer)),viewport:[2000,1125],pages:results,page_errors:errors,
    checks:["XML decoding","10 pages","text bounds","8px minimum body bottom padding","edge-label clearance","bound connector movement","embedded SVG loading offline","icon crop pixel variance","native reference link decoding"],
    limitations:"Not a desktop-editor save roundtrip or live Azure validation. Inspect PNG proofs for presentation quality."},null,2)+"\n");
} finally {await browser.close();}
