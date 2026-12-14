import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url));
const root=path.resolve(here,"../..");
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
const {chromium}=require("playwright");
const viewer=process.env.DIAGRAMS_VIEWER_SCRIPT;
if(!viewer)throw new Error("Set DIAGRAMS_VIEWER_SCRIPT to a local copy of the official diagrams.net viewer-static.min.js");
const preview=process.env.PREVIEW_DIR??"/private/tmp/compeer-architecture-comparison";
const input=await fs.readFile(path.join(root,"Compeer-Module-2.0-Architecture-Comparison.drawio"),"utf8");
const sha256=value=>createHash("sha256").update(value).digest("hex");
const browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_EXECUTABLE?{executablePath:process.env.CHROMIUM_EXECUTABLE}:{})});
const results=[],errors=[];
try{
  const context=await browser.newContext({viewport:{width:1920,height:1080},deviceScaleFactor:1});
  await context.setOffline(true);
  const page=await context.newPage();
  page.on("pageerror",error=>errors.push(String(error)));
  await page.setContent('<!doctype html><html><head><style>html,body{margin:0;background:white}#graph{position:absolute;left:0;top:0;width:1920px;height:1080px;overflow:hidden}</style></head><body><div id="graph"></div></body></html>');
  await page.addScriptTag({path:viewer});
  const count=await page.evaluate(xml=>{
    const parsed=new DOMParser().parseFromString(xml,"text/xml");
    if(parsed.querySelector("parsererror"))throw new Error("Invalid XML");
    window.diagramModels=[...parsed.querySelectorAll("diagram")].map(d=>({name:d.getAttribute("name"),model:d.firstElementChild.outerHTML}));
    window.currentGraph=null;
    return window.diagramModels.length;
  },input);
  if(count!==15)throw new Error(`Expected 15 pages, got ${count}`);
  await fs.mkdir(preview,{recursive:true});
  for(let index=0;index<count;index++){
    const result=await page.evaluate(n=>{
      if(window.currentGraph)window.currentGraph.destroy();
      const host=document.getElementById("graph");
      host.innerHTML="";
      const graph=new Graph(host);
      window.currentGraph=graph;
      graph.setEnabled(false);
      const model=mxUtils.parseXml(window.diagramModels[n].model);
      new mxCodec(model).decode(model.documentElement,graph.getModel());
      graph.view.scaleAndTranslate(1.2,0,0);
      graph.refresh();
      const cells=Object.values(graph.getModel().cells);
      const edges=cells.filter(cell=>cell.edge);
      const moveFailures=[];
      for(const edge of edges){
        if(!edge.target||!edge.source){moveFailures.push(edge.id);continue;}
        const before=graph.view.getState(edge).absolutePoints.at(-1).x;
        graph.moveCells([edge.target],10,0);
        const after=graph.view.getState(edge).absolutePoints.at(-1).x;
        if(Math.abs(after-before)<1)moveFailures.push(edge.id);
        graph.moveCells([edge.target],-10,0);
      }
      const overflow=[];
      for(const cell of cells){
        if(!cell.vertex||!cell.value)continue;
        const state=graph.view.getState(cell),bounds=state?.text?.boundingBox;
        if(!bounds)continue;
        if(bounds.x<0||bounds.y<0||bounds.x+bounds.width>1920||bounds.y+bounds.height>1080)overflow.push(cell.id);
        if(cell.parent?.vertex){
          const parent=graph.view.getState(cell.parent);
          if(bounds.x<parent.x-2||bounds.y<parent.y-2||bounds.x+bounds.width>parent.x+parent.width+2||bounds.y+bounds.height>parent.y+parent.height+2)overflow.push(cell.id);
        }
      }
      return {name:window.diagramModels[n].name,cells:cells.length,edges:edges.length,
        unbound_edges:edges.filter(cell=>!cell.source||!cell.target).length,
        connector_move_failures:moveFailures,label_overflows:overflow,rendered_svg:host.querySelectorAll("svg").length===1};
    },index);
    if(result.unbound_edges||result.connector_move_failures.length||result.label_overflows.length||!result.rendered_svg)throw new Error(JSON.stringify(result));
    await page.screenshot({path:path.join(preview,`native-${String(index+1).padStart(2,"0")}.png`)});
    results.push(result);
    console.log(`PASS ${result.name}: ${result.edges} connected edges, no text overflow`);
  }
  if(errors.length)throw new Error(errors.join("\n"));
  const report={reviewed_on:"2026-12-14",diagram_sha256:sha256(input),
    engine:"Official diagrams.net viewer-static.min.js loaded locally; browser context offline, no diagram upload",
    engine_sha256:sha256(await fs.readFile(viewer)),viewport:[1920,1080],pages:results,page_errors:errors,
    limitation:"Checks model rendering, text bounds and connector behavior; not a manual desktop editor / save-roundtrip test or live Azure validation."};
  await fs.writeFile(path.join(here,"validation.json"),JSON.stringify(report,null,2)+"\n");
}finally{await browser.close();}
