import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url));
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
let Canvas;
try {({Canvas}=require("skia-canvas"));}
catch {({Canvas}=createRequire(require.resolve("@oai/artifact-tool"))("skia-canvas"));}
const ctx=new Canvas(1,1).getContext("2d");
const W=1200,H=340,pages=[];
const palette={current:["#EDF6F2","#087461"],choice:["#EEF5FB","#246B9D"],
  design:["#FFF8E9","#956408"],external:["#F5F6F8","#77818D"]};
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&apos;"})[c]);
const sha=s=>createHash("sha256").update(s).digest("hex");
const glyphs={function:"Function_Apps",web:"App_Services",vmss:"VM_Scale_Sets",aks:"Kubernetes_Services",
  containers:"Worker_Container_App",storage:"Storage_Accounts",vault:"Key_Vaults",sql:"SQL_Database",
  postgres:"Azure_Database_PostgreSQL_Server",cosmos:"Azure_Cosmos_DB",bus:"Service_Bus",
  apim:"API_Management_Services",network:"Virtual_Networks",registry:"Container_Registries"};
const icons={};
for(const [k,v] of Object.entries(glyphs))icons[k]=await fs.readFile(path.join(here,"../review-presentation/icons",v+".svg"),"utf8");
let p;
function start(id,title,caption,pattern=null){p={id,title,caption,pattern,width:W,height:H,items:[]};pages.push(p);}
function txt(id,x,y,w,value,size=24,bold=false,parent=null,color="#26343D"){
  ctx.font=`${bold?"bold ":""}${size}px Arial`;
  const lines=String(value).split("\n").flatMap(s=>{
    const out=[];let line="";
    for(const word of s.split(" ")){const next=line?line+" "+word:word;
      if(ctx.measureText(word).width>w)throw Error(`${p.id}/${id}: oversized word ${word}`);
      if(line&&ctx.measureText(next).width>w){out.push(line);line=word;}else line=next;
    }out.push(line);return out;
  });
  const t={type:"text",id,x,y,w,h:Math.ceil(size*1.15)*lines.length+2,lines,size,bold,parent,color};p.items.push(t);return t;
}
function frame(id,x,y,w,h,kind="current",parent=null){p.items.push({type:"frame",id,x,y,w,h,kind,parent});}
function box(id,x,y,w,h,title,body,kind="current",glyph=null,parent=null){
  frame(id,x,y,w,h,kind,parent);const offset=glyph?52:0;
  if(glyph)p.items.push({type:"icon",id:id+"-icon",x:x+14,y:y+15,w:36,h:36,glyph,parent:id});
  const t=txt(id+"-title",x+14+offset,y+10,w-28-offset,title,24,true,id);
  if(body)txt(id+"-body",x+14+offset,t.y+t.h+3,w-28-offset,body,22,false,id);
}
function edge(id,source,target,points,kind="current"){
  p.items.push({type:"edge",id,source,target,points,kind});
}
function label(id,x,y,w,value,kind="external"){txt(id,x,y,w,value,21,true,null,palette[kind][1]);}
function note(value){txt("note",20,299,1160,value,22,false);}

start("01-composition","Compose peer patterns in the application root",
  "Module boundaries are not state boundaries. Shared platform resources remain under their existing owner.");
box("foundation",20,20,1160,76,"Platform-owned inputs","Approved subnet / DNS / monitoring IDs and scoped access","external","network");
frame("root",20,131,1160,144,"current");
label("root-heading",38,139,1120,"Application / environment root: one owner and compatible lifecycle","current");
box("services",40,176,420,82,"resource-services","Identity, storage and vault outputs","current","storage","root");
box("host",650,176,510,82,"web-app / windows-function-app","Plan, endpoint, optional Insights","current","web","root");
edge("platform-contract","foundation","root",[[600,96],[600,131]],"external");
edge("direct-output","services","host",[[460,217],[650,217]]);
label("outputs",477,182,160,"Direct outputs","current");
note("Create or reuse explicitly. A reused ID is not a transfer of ownership or an authorization grant.");

start("02-lifecycle","Keep one Terraform writer through every lifecycle transition",
  "Upgrade and retirement plans preserve retained data, stable addresses and shared-resource ownership.");
const stages=[["Publish","Pin tested versions"],["Compose","Create OR reuse"],["Provision","Inspect the plan"],["Qualify","Test contracts"],["Upgrade","Review migration"],["Retire","Retain owned data"]];
stages.forEach(([t,b],i)=>{box(`stage-${i}`,20+i*198,25,170,118,t,b,i===5?"external":"current");
  if(i)edge(`next-${i}`,`stage-${i-1}`,`stage-${i}`,[[20+i*198-28,77],[20+i*198,77]]);
});
box("freeze",20,185,325,104,"Transfer: freeze writers","Agree source, destination and rollback","external");
box("release",435,185,325,104,"Release without destroy","Remove source ownership deliberately","choice");
box("import",850,185,325,104,"Import + verify","Same IDs, one writer, no recreation","choice");
edge("release-source","freeze","release",[[345,226],[435,226]],"choice");
edge("import-target","release","import",[[760,226],[850,226]],"choice");
note("Disabling or rekeying can destroy. No blanket ignore_changes or universal create_before_destroy.");

function pairedHost(id,title,glyph,left,lower,limit,pattern){
  start(id,title,limit,pattern);
  box("routing",365,8,470,75,"Regional routing / readiness","Additional composition","design","network");
  box("primary",20,132,510,134,"Region A: regional pattern",left,"current",glyph);
  box("secondary",670,132,510,134,"Region B: additional root",lower,"design",glyph);
  edge("serve-a","routing","primary",[[365,46],[275,46],[275,132]],"design");
  edge("serve-b","routing","secondary",[[835,46],[925,46],[925,132]],"design");
  label("route-a",24,82,310,"Primary service path","external");
  label("route-b",965,82,215,"After readiness","design");
  note(limit);
}
pairedHost("03-functions","Windows Functions: regional host and explicit standby","function",
  "New plan: P1v3, 2 workers; zones selectable. Consumes supplied host storage.",
  "Second host and its own storage. Recover trigger / orchestration state; fence consumers.",
  "Shared inputs: private network, DNS, identity and telemetry. Test triggers, replay and data recovery.","windows-function-app");
pairedHost("04-web","Web apps: recover hosting and durable data separately","web",
  "New or reused plan; new P1v3 plan has 2 workers. Zones selectable.",
  "Second app / plan or approved reused capacity; deploy the same pinned artifact.",
  "Both origins need private access and healthy external data. Code rollback does not roll back data.","web-app");
pairedHost("05-vmss","VMSS: replace disposable hosts; keep state external","vmss",
  "Zonal instances; application health extension and automatic replacement.",
  "Regional scale set plus available gallery image, package and recovery capacity.",
  "External data and ingress are separate dependencies. Test image access, repair timing and transactions.","vmss-application");
pairedHost("06-aks","AKS: zonal nodes are not cross-region application recovery","aks",
  "Private Standard cluster; zonal system / user pools and workload identity.",
  "Second cluster; restore releases, identities, configuration and persistent volumes.",
  "Delivery owns manifests and pod settings; the storage owner supplies the volume recovery contract.","aks");
pairedHost("07-container-apps","Container Apps: replicate the environment and external state","containers",
  "New environment: zone redundant. App: 2+ minimum replicas and probes.",
  "Second environment / app, pinned image, regional secrets and private connectivity.",
  "Replica-local files are ephemeral. Recover durable state separately and validate revision readiness.","container-apps");

start("08-resource-services","Resource services: selectable geo protection, separate clean restore",
  "Storage, identity and vaults keep their declared resource owner; existing services are reused, not imported implicitly.","resource-services");
frame("storage-account",20,10,1160,142,"external");
label("storage-owner",40,17,1120,"One Storage account: select regional OR geo-redundancy","external");
box("storage",40,48,490,100,"Default: ZRS","Versioning, change feed, soft delete; eligible-blob PITR selectable","current","storage","storage-account");
box("geo",670,48,490,100,"Selectable: GRS / GZRS","Same account; asynchronous secondary. Verify lag and access.","choice","storage","storage-account");
box("vault",20,166,510,105,"Vault / identities: regional","Purge-protected new vault; explicit service grants","current","vault");
box("vault-b",670,166,510,105,"Recovery-region vault","Prepare secrets, certificates, identity grants and private access","design","vault");
edge("vault-prepare","vault","vault-b",[[530,218],[670,218]],"design");
note("Geo redundancy is one account; object replication and isolated backup are additional design.");

start("09-azure-sql","Azure SQL: geo backup restores a new database, not a warm replica",
  "Geo-replica and failover-group listeners are alternative additional compositions, not current pattern outputs.","azure-sql");
box("db",20,42,330,150,"Regional database","35-day retention where supported; zones selectable","current","sql");
box("backup",435,42,330,150,"Geo backup: default","Geo-restore uses the latest available replicated backup","current","storage");
box("restore",850,42,330,150,"Restored DB","Verify identity / private access; reconnect clients","design","sql");
edge("retain","db","backup",[[350,117],[435,117]]);
edge("restore-db","backup","restore",[[765,117],[850,117]],"design");
box("replica",20,225,1160,59,"Alternative design: geo-replica + listener","","design");
note("Basic retention is at most 7 days. Backup restore and replica promotion are different recovery paths.");

start("10-cosmos-db","Cosmos DB: one multi-region account, one Terraform owner",
  "Multiple regions are selectable; the pattern never creates independent regional accounts for one replica set.","cosmos-db");
frame("account",20,16,1160,224,"choice");
label("one-owner",40,26,1100,"One account contract: regional copies, account endpoint and one Terraform owner","choice");
box("writer",45,83,450,111,"Region A: single writer","Per-region zone redundancy defaults on","current","cosmos","account");
box("reader",705,83,450,111,"Region B: selectable copy","Ordered read region; automatic failover when multi-region","choice","cosmos","account");
edge("replicate","writer","reader",[[495,138],[705,138]],"choice");
label("async",513,65,182,"Replicate / promote","choice");
label("backup",40,258,1120,"Continuous30Days default; 7 days selectable. Clean restore creates a new resource.","external");
note("No multi-write, Strong or Bounded Staleness option. An unchanged account URL still needs SDK retry tests.");

start("11-postgresql","PostgreSQL: zonal HA and regional backup restore are distinct",
  "The current pattern provisions zonal HA and default-on geo backup, not a cross-region read replica.","postgresql");
frame("ha",20,18,560,226,"current");
label("ha-title",40,29,520,"Region A: synchronous zonal HA","current");
box("primary",40,86,235,116,"Primary","GP server","current","postgres","ha");
box("standby",325,86,235,116,"HA standby","Distinct zone","current","postgres","ha");
edge("sync","primary","standby",[[275,144],[325,144]]);
box("geo-backup",710,18,470,104,"Geo backup: default on","Geo-restore uses latest available backup","current","storage");
box("new-server",710,162,470,104,"Region B: restored server","Restore, recheck HA / grants, reconnect clients","design","postgres");
edge("protect","ha","geo-backup",[[580,65],[710,65]]);
edge("restore-server","geo-backup","new-server",[[945,122],[945,162]],"design");
note("Zonal HA can retain the server endpoint; geo-restore uses a new endpoint and needs a client handoff.");

start("12-service-bus","Service Bus: choose message replication or metadata-only recovery",
  "Neither cross-region option below is provisioned by the pattern. They are alternatives, not a combined configuration.","service-bus");
box("namespace",20,12,1160,77,"Configured: private Premium namespace","Queues / topics / subscriptions, duplicate detection and dead-letter handling","current","bus");
box("data-a",20,122,510,74,"Option A: Geo-Replication","Replicate message data and state","design","bus");
box("data-b",670,122,510,74,"Secondary region","Promote; verify client reconnect and lag","design","bus");
edge("message-copy","data-a","data-b",[[530,160],[670,160]],"design");
box("meta-a",20,216,510,74,"Option B: metadata Geo-DR","Namespace entities and configuration only","design","bus");
box("meta-b",670,216,510,74,"Secondary namespace","Messages require a separate replay design","design","bus");
edge("metadata-copy","meta-a","meta-b",[[530,254],[670,254]],"design");
note("Application contract: acknowledgments, ordering, idempotency, DLQ recovery and safe consumer activation.");

start("13-api-management","API Management: extend one service without duplicating ownership",
  "Classic Premium regional expansion is additional design; the checked-in pattern configures one region only.","api-management");
frame("service",20,12,1160,220,"external");
label("service-owner",40,24,1110,"One APIM service and Terraform owner; API / policy delivery has a separate writer","external");
box("gateway-a",40,83,500,115,"Region A: configured gateway","Classic Premium, zones, Internal VNet mode","current","apim","service");
box("gateway-b",660,83,500,115,"Region B: additional location","Extend service configuration; validate capacity and network support","design","apim","service");
edge("extend-service","gateway-a","gateway-b",[[540,140],[660,140]],"design");
label("backends",40,253,1120,"Each gateway needs healthy private backends, DNS, certificates and supported traffic routing.","external");
note("Gateway resilience does not recover backend data or API release history. Do not assume Premium v2 equivalence.");

start("14-resiliency","Compose recovery around the last complete business transaction",
  "Application-level behavior, not provisioned by the patterns. Regional availability and clean-data restoration require different controls.");
const tx=[["App accepts","Outbox / commit marker","web"],["DB commit","Retained clean point","sql"],["Queue + DLQ","Ack / safe replay","bus"],["Consumer","Inbox / idempotency","function"]];
tx.forEach(([t,b,g],i)=>{box(`tx-${i}`,20+i*300,25,260,145,t,b,"external",g);
  if(i)edge(`tx-edge-${i}`,`tx-${i-1}`,`tx-${i}`,[[20+i*300-40,85],[20+i*300,85]],"external");
});
box("restore-clean",20,195,560,100,"Clean restore boundary","Isolated protection, key access, verified recovery point","design","vault");
box("reprotect",620,195,560,100,"Recovered composition","Private access, healthy data, safe consumers and routing","design","network");
edge("recover-transaction","restore-clean","reprotect",[[580,241],[620,241]],"design");
note("Measure outage-to-transaction acceptance and committed loss across dependencies; then verify reprotection.");

const filename="Compeer-Module-2.0-Pattern-Design-Figures.drawio";
const output=path.join(here,filename),manifest=path.join(here,"figures.json");
try {
  const old=JSON.parse(await fs.readFile(manifest,"utf8"));
  if(sha(await fs.readFile(output))!==old.drawio_sha256)throw Error("Editable figure source has manual edits; merge before rebuilding.");
}catch(e){if(e.code!=="ENOENT")throw e;if(await fs.stat(output).then(()=>true,()=>false))throw Error("Unmanaged figure source exists; not overwritten.");}

function native(page){
  const by=new Map(page.items.map(i=>[i.id,i]));
  if(by.size!==page.items.length)throw Error(`${page.id}: duplicate ID`);
  const problems=[];
  for(const i of page.items){
    if(i.type==="edge"){if(!by.has(i.source)||!by.has(i.target))throw Error("Missing edge terminal");continue;}
    if(i.x<0||i.y<0||i.x+i.w>W||i.y+i.h>H)throw Error(`${page.id}/${i.id}: outside page`);
    if(i.parent){const a=by.get(i.parent);if(i.x<a.x||i.y<a.y||i.x+i.w>a.x+a.w||i.y+i.h>a.y+a.h)problems.push(`${page.id}/${i.id}: outside parent`);}
  }
  if(problems.length)throw Error(problems.join("\n"));
  const cells=['<mxCell id="0"/>','<mxCell id="1" parent="0"/>'];
  for(const i of page.items){
    if(i.type==="edge"){
      const a=by.get(i.source),b=by.get(i.target),f=i.points[0],l=i.points.at(-1);
      const middle=i.points.slice(1,-1).map(([x,y])=>`<mxPoint x="${x}" y="${y}"/>`).join("");
      cells.push(`<mxCell id="${i.id}" value="" edge="1" parent="1" source="${i.source}" target="${i.target}" style="edgeStyle=none;strokeColor=${palette[i.kind][1]};strokeWidth=2;endArrow=block;dashed=${i.kind==="design"?1:0};exitX=${(f[0]-a.x)/a.w};exitY=${(f[1]-a.y)/a.h};exitPerimeter=0;entryX=${(l[0]-b.x)/b.w};entryY=${(l[1]-b.y)/b.h};entryPerimeter=0;"><mxGeometry relative="1" as="geometry">${middle?`<Array as="points">${middle}</Array>`:""}</mxGeometry></mxCell>`);continue;
    }
    const parent=by.get(i.parent),x=i.x-(parent?.x??0),y=i.y-(parent?.y??0);let style,value="";
    if(i.type==="frame")style=`rounded=0;container=1;collapsible=0;fillColor=${palette[i.kind][0]};strokeColor=${palette[i.kind][1]};dashed=${i.kind==="design"?1:0};`;
    if(i.type==="icon")style=`shape=image;aspect=fixed;imageAspect=1;image=data:image/svg+xml,${encodeURIComponent(icons[i.glyph])};`;
    if(i.type==="text"){value=esc(i.lines.join("\n")).replace(/\n/g,"&#xa;");style=`text;html=0;whiteSpace=nowrap;overflow=visible;align=left;verticalAlign=top;spacing=0;lineHeight=1.15;fontFamily=Arial;fontSize=${i.size};fontStyle=${i.bold?1:0};fontColor=${i.color};strokeColor=none;fillColor=none;`;}
    cells.push(`<mxCell id="${i.id}" value="${value}" vertex="1" parent="${i.parent??"1"}" style="${esc(style)}"><mxGeometry x="${x}" y="${y}" width="${i.w}" height="${i.h}" as="geometry"/></mxCell>`);
  }
  return `<diagram id="${page.id}" name="${esc(page.title)}"><mxGraphModel page="1" pageScale="1" pageWidth="${W}" pageHeight="${H}" background="#FFFFFF"><root>${cells.join("\n")}</root></mxGraphModel></diagram>`;
}
const models=[],failures=[];
for(const page of pages){try{models.push(native(page));}catch(e){failures.push(e.message);}}
if(failures.length)throw Error(failures.join("\n"));
const xml=`<?xml version="1.0" encoding="UTF-8"?>\n<mxfile host="app.diagrams.net" type="device" compressed="false">${models.join("\n")}</mxfile>\n`;
await fs.writeFile(output,xml);
await fs.writeFile(manifest,JSON.stringify({created_on:"2026-12-17",filename,drawio_sha256:sha(xml),pages:pages.map(({items,...meta})=>({...meta,icons:items.filter(i=>i.type==="icon").length,edges:items.filter(i=>i.type==="edge").length}))},null,2)+"\n");
console.log(JSON.stringify({figures:pages.length,bytes:Buffer.byteLength(xml),source:filename}));
