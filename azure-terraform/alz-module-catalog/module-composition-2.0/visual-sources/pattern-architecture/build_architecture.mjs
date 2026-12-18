import fs from "node:fs/promises";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";

const here=path.dirname(fileURLToPath(import.meta.url)),root=path.resolve(here,"../..");
const filename="Compeer-Module-2.0-Pattern-Architecture.drawio",output=path.join(root,filename);
const manifest=path.join(here,"evidence.json");
const require=createRequire(path.join(process.env.RUNTIME_NODE_MODULES,"package.json"));
let Canvas;
try{({Canvas}=require("skia-canvas"));}
catch{({Canvas}=createRequire(require.resolve("@oai/artifact-tool"))("skia-canvas"));}
const ctx=new Canvas(1,1).getContext("2d"),W=2560,H=1680;
const sha=x=>createHash("sha256").update(x).digest("hex");
const esc=x=>String(x).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&apos;"})[c]);
try{
  const old=JSON.parse(await fs.readFile(manifest,"utf8"));
  if(sha(await fs.readFile(output))!==old.sha256)throw Error("Manual Draw.io edits detected; merge them before rebuilding. Output not overwritten.");
}catch(e){
  if(e.code!=="ENOENT")throw e;
  if(await fs.stat(output).then(()=>true,()=>false))throw Error("Existing Draw.io has no verified manifest; output not overwritten.");
}
const wordAudit=JSON.parse(await fs.readFile(path.join(root,"visual-sources/illustrated-design/document-evidence.json"),"utf8"));
if(sha(await fs.readFile(path.join(root,wordAudit.output)))!==wordAudit.output_sha256)throw Error("Reviewed Word changed; reconcile before rebuilding.");
const protectedFiles=[wordAudit.output,"Compeer-Module-2.0-Architecture-Review.drawio",
  "Compeer-Module-2.0-Resiliency-Visuals-v3.drawio","Compeer-Module-2.0-Architecture-Comparison (1).drawio",
  "visual-sources/illustrated-design/Compeer-Module-2.0-Pattern-Design-Figures.drawio"];
const protectedHashes={};
for(const n of protectedFiles)protectedHashes[n]=sha(await fs.readFile(path.join(root,n)));
const catalog=JSON.parse(await fs.readFile(path.join(root,"resiliency/catalog.json"),"utf8"));
const glyphs={network:"Virtual_Networks",dns:"DNS_Zones",logs:"Log_Analytics_Workspaces",function:"Function_Apps",
  aks:"Kubernetes_Services",sql:"SQL_Database",cosmos:"Azure_Cosmos_DB",bus:"Service_Bus",vault:"Key_Vaults",
  subnet:"Subnet",endpoint:"Private_Endpoint",storage:"Storage_Accounts",insights:"Application_Insights",
  alerts:"Alerts",web:"App_Services",vmss:"VM_Scale_Sets",containers:"Worker_Container_App",
  apim:"API_Management_Services",postgres:"Azure_Database_PostgreSQL_Server",registry:"Container_Registries"};
const icons={},iconSources={};
for(const [k,n] of Object.entries(glyphs)){
  const file=`visual-sources/review-presentation/icons/${n}.svg`;
  icons[k]=await fs.readFile(path.join(root,file),"utf8");iconSources[file]=sha(icons[k]);
}
const C={ink:"#26343D",muted:"#64717B",green:"#087461",blue:"#246B9D",amber:"#956408",red:"#A74343"};
const K={current:["#EDF6F2",C.green],choice:["#EEF5FB",C.blue],design:["#FFF8E9",C.amber],
  external:["#F5F6F8","#88929C"],proof:["#FCEEEE",C.red],white:["#FFFFFF","#D3DBDF"]};
const pages=[],problems=[];let p;
function text(id,x,y,w,value,size=24,bold=false,parent=null,color=C.ink){
  ctx.font=`${bold?"bold ":""}${size}px Arial`;
  const lines=String(value).split("\n").flatMap(s=>{
    const out=[];let line="";
    for(const word of s.split(" ")){
      if(ctx.measureText(word).width>w)problems.push(`${p.id}/${id}: word too wide: ${word}`);
      const next=line?`${line} ${word}`:word;
      if(line&&ctx.measureText(next).width>w){out.push(line);line=word;}else line=next;
    }out.push(line);return out;
  });
  const t={type:"text",id,x,y,w,h:Math.ceil(size*1.23)*lines.length+3,lines,size,bold,parent,color};p.items.push(t);return t;
}
function frame(id,x,y,w,h,kind="external",parent=null){p.items.push({type:"frame",id,x,y,w,h,kind,parent});}
function icon(id,x,y,key,size=48,parent=null){p.items.push({type:"icon",id,x,y,w:size,h:size,key,parent});}
function box(id,x,y,w,h,title,body="",kind="current",glyph=null,opt={}){
  frame(id,x,y,w,h,kind,opt.parent??null);const pad=opt.pad??20,offset=glyph?58:0;
  if(glyph)icon(`${id}-icon`,x+pad,y+pad,glyph,40,id);
  const t=text(`${id}-title`,x+pad+offset,y+pad,w-2*pad-offset,title,opt.titleSize??28,true,id);
  if(body)text(`${id}-body`,x+pad,t.y+t.h+8,w-2*pad,body,opt.size??24,false,id);
}
function heading(id,x,y,w,s){text(id,x,y,w,s,28,true,null,C.green);}
function edge(id,source,target,points,kind="external",label="",at=null){
  p.items.push({type:"edge",id,source,target,points,kind});
  if(label)text(`${id}-label`,at[0],at[1],at[2],label,at[3]??21,true,null,K[kind][1]);
}
function link(id,x,y,w,label,url){const t=text(id,x,y,w,label,20,true,null,C.blue);t.link=url;}
function start(n,name,title,subtitle,view,sections){
  p={id:`architecture-${n}`,number:n,name,title,sections,items:[]};pages.push(p);
  text("title",64,32,2250,title,44,true);
  text("page-count",2390,46,105,`${n} / 06`,24,true,null,C.muted);
  text("subtitle",64,102,2432,subtitle,25,false,null,C.muted);
  text("view",64,151,2432,view,21,true,null,C.blue);
  const legend=[["current","Configured"],["choice","Selectable"],["design","Additional design"],["external","External / app contract"],["proof","Verification"]];
  legend.forEach(([k,s],i)=>{frame(`legend-${i}`,64+i*350,197,330,34,k);text(`legend-text-${i}`,74+i*350,201,310,s,20,true,`legend-${i}`);});
  text("legend-rule",1844,201,652,"Color = provision status; labels name owners.",20,false,null,C.muted);
  frame("footer-line",64,1618,2432,1,"white");
  text("footer",64,1635,2432,`Word alignment: ${sections}. Design guidance, not deployment or live recovery certification.`,19,false,null,C.muted);
}

start("01","Architecture overview","Application patterns 2.0: the complete design at a glance",
  "Compose secured regional building blocks; keep ownership explicit; add recovery capabilities only where the workload requires them.",
  "OVERVIEW: arrows are dependency/release contracts. The runtime traffic and recovery flows are expanded on pages 2, 4 and 5.","1-7");
heading("catalog-h",64,266,430,"Publish reusable source");
heading("root-h",590,266,1335,"Compose the application environment");
heading("delivery-h",2040,266,456,"Deliver and verify");
box("catalog",64,320,430,635,"Platform module catalog",
  "Base modules expose service capabilities.\n\n2.0 patterns compose secured service-local children.\n\nPublish tested semantic versions, contracts and migration guidance.\n\nReusable source is not deployed state.","external",null,{size:26,titleSize:30});
box("foundation",590,320,1335,150,"Platform / existing service owners",
  "VNet, subnets, NSG/UDR, shared DNS, central LAW/AMPLS, and approved existing-service IDs with scoped access.","external","network");
frame("app-root",590,545,1335,410,"current");
text("app-root-title",615,566,1285,"Application / environment root: owner + state + scoped identity",30,true,"app-root",C.green);
text("app-root-sub",615,614,1285,"Pin pattern versions. Select create/reuse. Wire outputs. Root owns providers and backend.",25,false,"app-root");
box("services",615,686,530,230,"Application dependencies","resource-services: identity, storage, vault; optional configuration and telemetry.","white","storage",{parent:"app-root",size:25});
box("host",1270,686,630,230,"Host + selected data services","Function / Web / VMSS / AKS / Containers / APIM; SQL / PostgreSQL / Cosmos / Bus.","white","function",{parent:"app-root",size:25});
edge("release-pin","catalog","app-root",[[494,690],[590,690]],"external","Pin release",[500,625,86,19]);
edge("foundation-contract","foundation","app-root",[[1257,470],[1257,545]],"external","IDs + rights + readiness",[1290,493,560,22]);
edge("dependency-outputs","services","host",[[1145,805],[1270,805]],"current","Outputs",[1151,760,112,21]);
box("delivery",2040,320,456,280,"Application delivery","Own artifacts, API/policy releases, migrations, keys and runtime behavior. Do not overwrite Terraform-owned fields.","external","registry",{size:25});
box("qualification",2040,710,456,245,"Composition verification","Check contracts and private access; test transaction recovery and safe failback. Targets are external inputs.","proof","alerts",{size:24});
edge("release-handoff","app-root","delivery",[[1925,765],[1982,765],[1982,460],[2040,460]],"external");
edge("verify-release","delivery","qualification",[[2268,600],[2268,710]],"proof","Integration + drills",[2050,645,210,20]);
heading("scenario-h",64,1008,2432,"Three failure scenarios need different controls, owners and evidence");
box("zone",64,1066,778,245,"Host / zone loss","Supported zonal capacity + health checks. Function/Web plan zones are selectable, not enabled by default. A healthy node is not proof of a healthy transaction.","current","vmss",{size:25});
box("region",891,1066,778,245,"Regional outage","Additional runtime, private routes, healthy data and safe consumer activation. Reuse shared service contracts; do not split one Cosmos account or APIM service into competing states.","design","network",{size:25});
box("corruption",1718,1066,778,245,"Corruption / ransomware","Retained clean points + key access + supported isolation/immutability. Reconcile the database, queue and business transaction. Replication can copy corruption.","design","vault",{size:25});
box("principles",64,1372,1170,188,"Composition and lifecycle invariant","One writer per resource and setting. State follows ownership, permissions, lifecycle and blast radius, not each leaf module. Reused IDs do not transfer ownership.","external",null,{size:25});
box("proof",1284,1372,1212,188,"Qualification invariant","Azure capability != pinned module configuration != measured workload outcome. Assess all 13 questions; verify end-to-end RPO/RTO, client continuity, reprotection and the deployment path.","proof",null,{size:25});

start("02","Private composition","Compose private connectivity and observability without duplicate owners",
  "Platform publishes shared network and monitoring contracts. Application patterns own new service-local endpoints, zone groups and instrumentation.",
  "RUNTIME VIEW: arrows show named traffic, DNS association or telemetry. Ordinary Function/Web PaaS hosts do not reside inside the VNet.","2.0-2.2");
box("client",64,490,340,205,"Private client","Approved private route and DNS resolution to the app endpoint.","external",null,{size:25});
frame("vnet",520,285,1180,730,"external");
icon("vnet-icon",544,310,"network",48,"vnet");
text("vnet-title",610,315,1040,"Platform-owned VNet, subnets, NSG/UDR and routes",29,true,"vnet");
frame("endpoint-subnet",545,400,610,570,"white","vnet");
text("pe-subnet-title",568,423,560,"Private endpoint subnet",27,true,"endpoint-subnet");
box("app-pe",570,510,560,145,"App endpoint + DNS zone group","Application infrastructure owns new PE and zone group.","current","endpoint",{parent:"endpoint-subnet",size:23,titleSize:25});
box("service-pe",570,780,560,145,"Dependency endpoints","New storage, vault, database or Bus endpoint; reused endpoints retain owner.","current","endpoint",{parent:"endpoint-subnet",size:23,titleSize:25});
box("integration",1230,750,440,190,"Delegated integration subnet","Outbound application traffic, not inbound Private Link.","external","subnet",{parent:"vnet",size:24,titleSize:26});
box("dns",1830,285,666,160,"Shared DNS zones + VNet links","Platform is the one writer. Apps associate new endpoints using zone groups.","external","dns",{size:24});
box("app",1830,510,666,145,"Private Function / Web host","Public access disabled; host consumes approved subnet IDs.","current","function",{size:24});
box("data",1830,805,666,145,"Private dependencies","Azure PaaS service; access also requires scoped data-plane permissions.","external","storage",{size:24});
edge("ingress-client","client","app-pe",[[404,580],[570,580]],"external","Inbound",[418,539,135,21]);
edge("ingress-pe","app-pe","app",[[1130,580],[1830,580]],"external","Private Link ingress",[1370,596,370,22]);
edge("app-egress","app","integration",[[2163,655],[2163,700],[1755,700],[1755,830],[1670,830]],"external","VNet egress",[1757,723,330,21]);
edge("integration-pe","integration","service-pe",[[1230,850],[1130,850]],"external");
edge("private-service","service-pe","data",[[850,925],[850,990],[1770,990],[1770,881],[1830,881]],"external","Service-specific private path",[1240,953,500,21]);
edge("dns-association","app-pe","dns",[[1130,535],[1740,535],[1740,365],[1830,365]],"external","DNS zone group",[1450,478,270,21]);
box("nic",64,790,340,245,"No endpoint NSG sprawl","Azure creates PE NICs. Subnet policy is platform-owned; do not build a NIC or NSG per PE.","external",null,{size:24,titleSize:26});
heading("obs-h",64,1060,2432,"Observability: one component writer, shared destinations and explicit security readiness");
box("law",64,1120,700,190,"Central LAW / AMPLS","Platform owns workspace, private monitoring destination and baseline policy.","external","logs",{size:25});
box("insights",930,1120,700,190,"Workspace-based Insights","Create or reuse through secured pattern inputs. Private access and Entra instrumentation readiness are required by default.","current","insights",{size:24,titleSize:26});
box("alerts",1796,1120,700,190,"Application alerts + grants","App-scoped writers manage telemetry grants, diagnostics and alerts; reuse central action groups.","current","alerts",{size:24,titleSize:26});
edge("telemetry-destination","insights","law",[[930,1210],[764,1210]],"external","Telemetry",[775,1165,145,20]);
edge("telemetry-alerts","insights","alerts",[[1630,1210],[1796,1210]],"external","Signals",[1660,1165,125,20]);
box("rights",64,1370,1170,190,"Access contract != ID contract","Publish producer owner, output version, consumer, scoped authorization and readiness. Verify DNS, route, TLS, IAM propagation and runtime access; a successful apply does not prove readiness.","external",null,{size:25});
box("single-writer",1284,1370,1212,190,"Avoid duplicate telemetry and shared-service mutation","Choose host OR resource-services as the Insights writer. Reuse does not import resources or authorize changes. Weaker telemetry security settings require explicit exception inputs.","choice",null,{size:25});

start("03","Lifecycle and handoff","Let ownership and lifecycle define state; keep dependency handoffs explicit",
  "Patterns remain reusable children. Execution roots configure providers/backends and own resources through independently scoped deployment identities.",
  "STATE / RELEASE VIEW: arrows show data contracts and lifecycle transitions, not network traffic. Same HCP project does not mean one identity.","2.1-3.0; 7.0");
box("producer",64,285,630,325,"Producer: platform / existing owner","Shared infrastructure state\n\nPublish only approved IDs and contract versions. Retain shared DNS, networks, existing service containers and recovery responsibilities.","external","network",{size:25});
frame("consumer",850,285,1110,325,"current");
text("consumer-title",874,309,1060,"Consumer: app / environment root + infrastructure state",29,true,"consumer");
box("peer-a",874,388,480,185,"resource-services","Stable role keys; explicit create OR reuse; declare grant writers.","white","storage",{parent:"consumer",size:24,titleSize:26});
box("peer-b",1440,388,496,185,"Host / data patterns","Consume direct outputs. Service-local children share the declared lifecycle.","white","web",{parent:"consumer",size:24,titleSize:26});
edge("producer-contract","producer","consumer",[[694,447],[850,447]],"external","Scoped IDs",[704,399,136,20]);
edge("peer-values","peer-a","peer-b",[[1354,480],[1440,480]],"current");
box("delivery",2116,285,380,325,"Delivery owner","Artifacts, API policies, configuration values and runtime behavior. No second writer for Terraform-owned settings or revisions.","external","registry",{size:24,titleSize:27});
edge("delivery-contract","consumer","delivery",[[1960,447],[2116,447]],"external","Readiness",[1971,399,132,20]);
text("runtime-baselines",64,620,2432,"Runtime defaults: Web P1v3 / 2 workers; AKS Standard / 3+ system nodes; new Container Apps zonal environment / 2+ replicas.",22,true,null,C.muted);
box("state-split",64,657,1170,176,"Split state for a real boundary","Different owner, permissions, lifecycle or blast radius justify a split. Same-owner, tightly coupled dependencies can stay together. Scope output access; avoid broad state access for one ID.","external",null,{size:24});
box("service-detail",1284,657,1212,176,"Resource-level ownership, not subscription-wide ownership","App can own a DB on an existing SQL server or entities in shared Bus. Standard App Configuration: create/reuse; delivery owns keys/flags; resource owner supplies regional recovery. AKS PV recovery has a named storage owner.","external",null,{size:24});
heading("lifecycle-h",64,868,2432,"Normal lifecycle: verify compatibility and the plan before each ownership-changing action");
const stages=[
  ["Publish","Test base + patterns. Immutable releases and migration notes."],
  ["Compose","Pin release. Create/reuse explicitly. Wire stable contracts."],
  ["Provision","Apply producers first. Check IAM/DNS/host readiness."],
  ["Qualify","Negative tests, private integration, recovery and upgrade evidence."],
  ["Upgrade","Review drift and replacements. Reconcile recovery topology."],
  ["Retire","Drain consumers. Retain data. Delete only owned resources."]];
stages.forEach(([t,b],i)=>{
  box(`stage-${i}`,64+i*412,930,372,223,t,b,i===3?"proof":"current",null,{size:24,titleSize:28});
  if(i)edge(`stage-edge-${i}`,`stage-${i-1}`,`stage-${i}`,[[64+i*412-40,1020],[64+i*412,1020]],"external");
});
heading("transfer-h",64,1190,2432,"Cross-state transfer is explicit: moved blocks alone do not move ownership between states");
box("freeze",64,1250,700,135,"1. Freeze both writers","Agree source, destination, backup/state access and rollback.","external",null,{size:24,titleSize:27,pad:18});
box("release",930,1250,700,135,"2. Release without destroy","Deliberately remove source ownership; retain the actual resource.","choice",null,{size:24,titleSize:27,pad:18});
box("import",1796,1250,700,135,"3. Import and verify","Same resource IDs; no recreation; confirm one writer before resuming.","choice",null,{size:24,titleSize:27,pad:18});
edge("transfer-release","freeze","release",[[764,1318],[930,1318]],"choice");
edge("transfer-import","release","import",[[1630,1318],[1796,1318]],"choice");
box("guards",64,1440,2432,145,"Lifecycle guardrails","Disabling, rekeying, renaming or create-to-reuse can delete/replace. Avoid blanket ignore_changes or create_before_destroy. Plan globally unique names and retained data. Locks/prevent_destroy supplement controls; removing configuration can remove lifecycle protection.","external",null,{size:24,titleSize:27});

start("04","Regional composition","Regional resilience: compose two app roots, not two owners for one service",
  "Illustrative private Function workload. Separate regional roots isolate failure domains; green is current, dashed amber requires added composition.",
  "RECOVERY TOPOLOGY: dashed links are design handoffs, not automatic copies. Regional hosts/storage/vaults are separate; Cosmos retains one account owner.","5.2-5.4; 6.0-6.2");
box("router",850,270,860,150,"Regional routing + readiness contract","Select an approved private routing mechanism; activate only healthy data/consumers.","design","network",{size:24,titleSize:28});
frame("region-a",64,460,1000,710,"current");
text("region-a-title",88,478,950,"Region A: current application root / workspace",29,true,"region-a",C.green);
frame("region-b",1496,460,1000,710,"design");
text("region-b-title",1520,478,950,"Region B: additional root / workspace",29,true,"region-b",C.amber);
edge("route-a","router","region-a",[[850,330],[564,330],[564,460]],"design","Primary path",[590,357,230,21]);
edge("route-b","router","region-b",[[1710,330],[1996,330],[1996,460]],"design","After readiness",[1740,357,240,21]);
const regionalRows=[
  ["host","Function host","New P1v3 plan: 2 workers; zones selectable. Consumes supplied host storage.","Second host + artifact; consumers disabled until the recovery contract is ready.","function","Pinned code; separate state"],
  ["storage","Host storage","Separate account for this host. resource-services can create it; new storage defaults ZRS.","Its own host account. Recover trigger and Durable orchestration state deliberately.","storage","Separate host accounts"],
  ["vault","Keys, secrets and grants","New vault is purge-protected. Explicit identity/service grants and private access.","Recovery-region vault, secrets/certificates, grants and DNS/private routes prepared.","vault","Prepared, not automatic copies"],
  ["bus","Premium Service Bus","Private namespace and declared entities. No regional message replication configured.","Choose one-namespace data replication (same owner) OR a second namespace with metadata/replay.","bus","Only if designed; see page 5"]];
regionalRows.forEach(([id,t,a,b,g,label],i)=>{
  const y=546+i*150;
  box(`${id}-a`,88,y,952,126,t,a,"current",g,{parent:"region-a",size:22,titleSize:26,pad:16});
  box(`${id}-b`,1520,y,952,126,id==="bus"?"Regional message recovery":t,b,"design",g,{parent:"region-b",size:22,titleSize:26,pad:16});
  edge(`${id}-contract`,`${id}-a`,`${id}-b`,[[1040,y+65],[1520,y+65]],"design",label,[1090,y+17,380,20]);
});
frame("cosmos-account",64,1217,2432,240,"choice");
text("cosmos-account-title",88,1235,2375,"One Cosmos DB account + one Terraform writer: selectable regions, single write region and one account endpoint",28,true,"cosmos-account",C.blue);
box("cosmos-a",88,1295,952,105,"Region A: writer","Zone redundancy defaults on; Continuous30Days default, 7 days selectable.","current","cosmos",{parent:"cosmos-account",size:23,titleSize:26,pad:14});
box("cosmos-b",1520,1295,952,105,"Region B: selectable read region","Ordered region; automatic failover only when multiple regions are configured.","choice","cosmos",{parent:"cosmos-account",size:23,titleSize:26,pad:14});
edge("cosmos-replication","cosmos-a","cosmos-b",[[1040,1350],[1520,1350]],"choice","Replication / promotion",[1085,1302,390,21]);
text("cosmos-limits",88,1414,2375,"No multi-write, Strong or Bounded Staleness option. Test SDK retries and clean restore to a new resource.",22,true,"cosmos-account",C.blue);
box("sequence",64,1470,1510,132,"Recovery dependency gates, not a routine Terraform apply","Fence writers/consumers > verify data, keys and private access > activate consumers > route and test a real transaction > reprotect and reconcile IaC.","external",null,{size:23,titleSize:27,pad:16});
box("apim-one-owner",1624,1470,872,132,"APIM: one service owner","Classic Premium adds a location under the same owner. Validate backend, DNS and certificates; do not assume Premium v2 equivalence.","design","apim",{size:22,titleSize:25,pad:16});

start("05","Resiliency deep dive","Data, messaging and clean recovery: select the right recovery mechanism",
  "Backup restore, replica promotion and application replay solve different problems. None is an independently isolated backup by default.",
  "RESILIENCY VIEW: current resources, additional recovery choices, application transaction semantics, and post-failover dependencies.","4.0-6.2");
frame("sql",64,280,1170,320,"external");
text("sql-title",88,300,1120,"Azure SQL: regional PITR and geo-restore are different",28,true,"sql");
box("sql-db",88,365,330,160,"Regional DB","35-day PITR where supported; optional LTR. Basic <=7 days.","current","sql",{parent:"sql",size:22,titleSize:25,pad:14});
box("sql-geo",487,365,330,160,"Geo backup","Latest available replicated backup, not arbitrary regional PITR.","current","storage",{parent:"sql",size:22,titleSize:25,pad:14});
box("sql-restore",886,365,324,160,"New DB","Restore, recheck grants/private path, reconnect clients.","design","sql",{parent:"sql",size:22,titleSize:25,pad:14});
edge("sql-retain","sql-db","sql-geo",[[418,440],[487,440]],"current");
edge("sql-recover","sql-geo","sql-restore",[[817,440],[886,440]],"design");
text("sql-alternative",88,544,1120,"Regional PITR selects a retained point. Geo-replica + listener is additional design.",23,true,"sql",C.amber);
frame("pg",1284,280,1212,320,"external");
text("pg-title",1308,300,1160,"PostgreSQL: zonal HA != regional backup restore",28,true,"pg");
box("pg-primary",1308,365,340,160,"Zonal HA","General Purpose; synchronous standby in another zone.","current","postgres",{parent:"pg",size:23,titleSize:26,pad:14});
box("pg-backup",1728,365,340,160,"Geo backup","On by default; select at creation. Latest available geo restore.","current","storage",{parent:"pg",size:23,titleSize:26,pad:14});
box("pg-restore",2148,365,324,160,"New server","New endpoint; recheck HA, backup and grants.","design","postgres",{parent:"pg",size:23,titleSize:26,pad:14});
edge("pg-retain","pg-primary","pg-backup",[[1648,440],[1728,440]],"current");
edge("pg-recover","pg-backup","pg-restore",[[2068,440],[2148,440]],"design");
text("pg-retention",1308,544,1160,"Regional PITR: retained point, 7-35d (default 35). No cross-region replica.",23,true,"pg",C.amber);
frame("storage-account",64,640,1170,290,"external");
text("storage-account-title",88,660,1120,"Storage: one account, alternative redundancy settings",28,true,"storage-account");
box("storage-zrs",88,725,510,126,"Default: ZRS","Versioning, change feed, 30-day soft delete; eligible-blob PITR selectable.","current","storage",{parent:"storage-account",size:23,titleSize:26,pad:14});
box("storage-geo",700,725,510,126,"Selectable GRS / GZRS","Same account; asynchronous secondary. Verify Last Sync Time and access.","choice","storage",{parent:"storage-account",size:23,titleSize:26,pad:14});
text("storage-limits",88,880,1120,"PITR < soft-delete days. Object replication is separate and block-blob-only.",23,true,"storage-account");
frame("messaging",1284,640,1212,290,"external");
text("messaging-title",1308,660,1160,"Messaging: two alternatives; neither is configured",28,true,"messaging");
box("bus-data",1308,725,540,126,"Geo-Replication","Message data + state; one namespace hostname. Promotion remains a recovery action.","design","bus",{parent:"messaging",size:23,titleSize:26,pad:14});
box("bus-meta",1932,725,540,126,"Metadata Geo-DR","Two namespaces + alias; metadata only. Messages need a separate replay design.","design","bus",{parent:"messaging",size:23,titleSize:26,pad:14});
text("bus-limits",1308,880,1160,"Do not combine options. Recover DLQs; test ordering/replay. Assess Event Grid separately.",22,true,"messaging");
heading("tx-heading",64,970,2432,"Recover one consistent business transaction; these semantics belong to the application, not the patterns");
const tx=[["App accepts","Outbox / commit marker","web"],["Database commit","Retained clean point","sql"],["Queue + DLQ","Acknowledgment / replay","bus"],["Consumer effect","Inbox / idempotency","function"]];
tx.forEach(([t,b,g],i)=>{
  box(`tx-${i}`,64+i*620,1030,572,130,t,b,"external",g,{size:25,titleSize:27,pad:18});
  if(i)edge(`tx-edge-${i}`,`tx-${i-1}`,`tx-${i}`,[[64+i*620-48,1095],[64+i*620,1095]],"external");
});
box("clean-boundary",64,1200,1170,170,"Clean-data protection boundary","Retained clean points + usable keys + separate deletion authority. Add supported immutable backup and Resource Guard/multi-user authorization where required. Patterns do not provision this isolation.","design","vault",{size:24,titleSize:27});
box("transaction-proof",1284,1200,1212,170,"Measure the recovered transaction, not isolated service SLAs","End-to-end RPO is not the largest component RPO. Measure RTO from outage onset to accepted transaction; reconcile acknowledged loss and safe replay. Code rollback is not data restore.","proof","alerts",{size:24,titleSize:27});
box("reprotect",64,1412,1170,172,"Reprotect before failback","Verify actual redundancy, backup/retention, lag, IAM and monitoring. Unplanned customer-managed Storage failover leaves local redundancy until geo protection is re-enabled. Re-seed and verify the return path.","design",null,{size:24,titleSize:27});
box("control-plane",1284,1412,1212,172,"The deployment path must survive too","HCP Terraform state/output access, Azure DevOps pipelines, recovery runners, DNS/egress, identities, artifacts and source must work without Region A. Test a supported fallback; reconcile topology before routine applies resume.","external",null,{size:24,titleSize:27});

start("06","Capabilities and verification","Pattern capabilities and the complete module-design review",
  "New-resource defaults only. Reused resources keep their owner and need configuration evidence. C = configured, S = selectable, N = not provisioned.",
  "CAPABILITY MATRIX: these statuses describe the checked-in patterns, not guaranteed Azure outcomes or measured workload RPO/RTO.","4.0-5.5; 7.0");
const rows=[
  ["resource-services","vault","C: Storage ZRS","S: geo Storage; vault-specific","S: eligible blob PITR","N: service contract; vault Microsoft","N: recovery handoff"],
  ["windows-function-app","function","S: plan zones (off)","N: second host + routing","N: host state external","N: app recovery contract","N: regional hostname"],
  ["web-app","web","S: plan zones (off)","N: second app + routing","N: data external","N: app recovery contract","N: regional hostname"],
  ["vmss-application","vmss","C: zonal instances","N: regional scale set","N: durable state external","C: instance repair; N: region","N: ingress handoff"],
  ["aks","aks","C: zonal node pools","N: second cluster","N: PV / app recovery","N: regional recovery contract","N: regional ingress"],
  ["container-apps","containers","C: new zonal env","N: second environment","N: durable state external","N: regional recovery contract","N: regional origin"],
  ["api-management","apim","C: classic Premium zones","N: additional location","N: API / release recovery","N: regional recovery contract","N: gateway + backend"],
  ["azure-sql","sql","S: database zones","C: geo backup; N: replica","C: 35d; Basic <=7d","N: restore / failover workflow","N: listener / restore handoff"],
  ["cosmos-db","cosmos","C: per-region default","S: ordered single-write regions","C: 30d default; S: 7d","S: auto if multi-region","C: account URL; test SDK"],
  ["postgresql","postgres","C: zonal HA","C: geo backup on; N: replica","C: 35d default; 7-35d","N: regional restore workflow","N: new server endpoint"],
  ["service-bus","bus","C: Premium managed AZ","N: data / metadata recovery","N: message replay","N: regional promotion workflow","N: regional continuity"]];
const widths=[360,320,480,400,465,407],xs=[64];for(const w of widths)xs.push(xs.at(-1)+w);
frame("matrix-header",64,280,2432,56,"external");
["Pattern","Zone / host","Regional protection","Data recovery","Recovery authority","Client endpoint"].forEach((s,i)=>text(`matrix-head-${i}`,xs[i]+12,293,widths[i]-24,s,23,true,"matrix-header"));
rows.forEach((r,i)=>{
  const y=336+i*58;frame(`matrix-row-${i}`,64,y,2432,58,i%2?"external":"white");
  icon(`pattern-icon-${i}`,74,y+10,r[1],37,`matrix-row-${i}`);
  text(`pattern-name-${i}`,123,y+14,285,r[0],21,true,`matrix-row-${i}`);
  r.slice(2).forEach((s,j)=>{
    const kind=s.startsWith("C")?"current":s.startsWith("S")?"choice":"design";
    frame(`matrix-cell-${i}-${j}`,xs[j+1]+2,y+2,widths[j+1]-4,54,kind,`matrix-row-${i}`);
    text(`matrix-value-${i}-${j}`,xs[j+1]+12,y+9,widths[j+1]-24,s,21,false,`matrix-cell-${i}-${j}`);
  });
});
text("matrix-isolation",64,995,2432,"Independently isolated immutable backup = N for all 11 patterns. Geo backup != warm replica; soft delete / PITR / purge protection != isolation.",24,true,null,C.amber);
heading("questions-h",64,1050,2432,"All 13 questions remain applicable for disposition; record native capability, selected config and integration evidence separately");
const questions=[
  ["Replication",[["R01","Topology: data, metadata or messages?"],["R02","Transaction loss and consistency boundary?"],["R03","Seed, health, lag and readiness gates?"]]],
  ["Routing and recovery",[["T01","Authority, force conditions and fencing?"],["T02","Dependency sequence and reprotection?"],["T03","Endpoint, DNS, TLS and client changes?"],["T04","Probe cadence, thresholds and grace?"]]],
  ["State and messages",[["P01","Clean points, retention and restore limits?"],["P02","Isolation, key access and deletion rights?"],["P03","DLQ, replay, ordering and Event Grid?"]]],
  ["Tier and dependencies",[["F01","SKU, region, provider/API and quota?"],["F02","Capacity, replica, backup and transfer cost?"],["F03","Shared dependencies and recovery pipeline?"]]]];
questions.forEach(([title,qs],i)=>{
  const x=64+i*620;frame(`questions-${i}`,x,1110,572,315,"external");
  text(`questions-title-${i}`,x+18,1128,536,title,27,true,`questions-${i}`);
  qs.forEach(([id,t],j)=>text(`question-${id}`,x+18,1182+j*55,536,`${id}  ${t}`,23,false,`questions-${i}`));
});
text("timing",64,1450,2432,"VMSS timing: health interval 15s, 3 probes, default grace 600s; automatic repair has a separate PT30M grace. These settings do not establish workload RTO.",23,true);
text("qualification",64,1496,2432,"Qualify releases with negative/contract tests, private-path and IAM integration, upgrade/import plans, retained-data retirement and complete-composition recovery drills.",24);
link("ref-word",64,1560,670,"Detailed pattern profiles and design: reviewed Word",wordAudit.output);
link("ref-composition",830,1560,430,"Terraform composition","https://developer.hashicorp.com/terraform/language/modules/develop/composition");
link("ref-backup",1350,1560,460,"Azure backup isolation","https://learn.microsoft.com/en-us/azure/backup/azure-backup-data-protection-best-practices");
link("ref-reliability",1900,1560,590,"Azure reliability guidance","https://learn.microsoft.com/en-us/azure/well-architected/reliability/");

for(const [number,id,url] of [
  [3,"guards-title","https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle"],
  [4,"cosmos-account-title","https://learn.microsoft.com/en-us/azure/reliability/reliability-cosmos-db-nosql"],
  [4,"apim-one-owner-title","https://learn.microsoft.com/en-us/azure/reliability/reliability-api-management"],
  [5,"sql-title","https://learn.microsoft.com/en-us/azure/azure-sql/database/recovery-using-backups?view=azuresql"],
  [5,"pg-title","https://learn.microsoft.com/en-us/azure/postgresql/backup-restore/concepts-backup-restore"],
  [5,"storage-account-title","https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy"],
  [5,"messaging-title","https://learn.microsoft.com/en-us/azure/reliability/reliability-service-bus"]
])pages[number-1].items.find(i=>i.id===id).link=url;

function native(page){
  const by=new Map(page.items.map(i=>[i.id,i]));if(by.size!==page.items.length)problems.push(`${page.id}: duplicate IDs`);
  const labels=page.items.filter(i=>i.type==="text");
  for(const i of page.items){
    if(i.type==="edge"){
      const a=by.get(i.source),b=by.get(i.target);
      if(!a||!b)problems.push(`${page.id}/${i.id}: missing terminal`);
      continue;
    }
    if(i.x<0||i.y<0||i.x+i.w>W||i.y+i.h>H)problems.push(`${page.id}/${i.id}: outside page`);
    if(i.parent){const a=by.get(i.parent);
      if(!a||i.x<a.x||i.y<a.y||i.x+i.w>a.x+a.w||i.y+i.h>a.y+a.h)problems.push(`${page.id}/${i.id}: outside parent`);
      if(a&&i.id.endsWith("-body")&&a.y+a.h-i.y-i.h<8)problems.push(`${page.id}/${i.id}: bottom padding <8px`);
    }
  }
  for(let a=0;a<labels.length;a++)for(let b=a+1;b<labels.length;b++){
    const x=labels[a],y=labels[b];
    ctx.font=`${x.bold?"bold ":""}${x.size}px Arial`;const xw=Math.max(...x.lines.map(s=>ctx.measureText(s).width));
    ctx.font=`${y.bold?"bold ":""}${y.size}px Arial`;const yw=Math.max(...y.lines.map(s=>ctx.measureText(s).width));
    if(Math.min(x.x+xw,y.x+yw)-Math.max(x.x,y.x)>2&&Math.min(x.y+x.h,y.y+y.h)-Math.max(x.y,y.y)>2)problems.push(`${page.id}: text collision ${x.id}/${y.id}`);
  }
  const cells=['<mxCell id="0"/>','<mxCell id="1" parent="0"/>'];
  for(const i of page.items){
    if(i.type==="edge"){
      const a=by.get(i.source),b=by.get(i.target),f=i.points[0],l=i.points.at(-1);
      const pts=i.points.slice(1,-1).map(([x,y])=>`<mxPoint x="${x}" y="${y}"/>`).join("");
      cells.push(`<mxCell id="${i.id}" value="" edge="1" parent="1" source="${i.source}" target="${i.target}" style="edgeStyle=none;rounded=0;strokeColor=${K[i.kind][1]};strokeWidth=2;endArrow=block;endFill=1;dashed=${i.kind==="design"?1:0};exitX=${(f[0]-a.x)/a.w};exitY=${(f[1]-a.y)/a.h};exitPerimeter=0;entryX=${(l[0]-b.x)/b.w};entryY=${(l[1]-b.y)/b.h};entryPerimeter=0;"><mxGeometry relative="1" as="geometry">${pts?`<Array as="points">${pts}</Array>`:""}</mxGeometry></mxCell>`);continue;
    }
    const parent=by.get(i.parent),x=i.x-(parent?.x??0),y=i.y-(parent?.y??0);let style,value="";
    if(i.type==="frame")style=`rounded=0;container=1;collapsible=0;recursiveResize=0;fillColor=${K[i.kind][0]};strokeColor=${K[i.kind][1]};strokeWidth=1.2;dashed=${i.kind==="design"?1:0};`;
    if(i.type==="icon")style=`shape=image;aspect=fixed;imageAspect=1;image=data:image/svg+xml,${encodeURIComponent(icons[i.key])};`;
    if(i.type==="text"){value=esc(i.lines.join("\n")).replace(/\n/g,"&#xa;");style=`text;html=0;whiteSpace=nowrap;overflow=visible;align=left;verticalAlign=top;spacing=0;lineHeight=1.23;fontFamily=Arial;fontSize=${i.size};fontStyle=${i.bold?1:0};fontColor=${i.color};strokeColor=none;fillColor=none;`;}
    const cell=`<mxCell id="${i.id}" value="${value}" vertex="1" parent="${i.parent??"1"}" style="${esc(style)}"><mxGeometry x="${x}" y="${y}" width="${i.w}" height="${i.h}" as="geometry"/></mxCell>`;
    cells.push(i.link?`<object id="${i.id}" label="${value}" link="${esc(i.link)}">${cell.replace(` id="${i.id}"`,"").replace(` value="${value}"`,"")}</object>`:cell);
  }
  return `<diagram id="${page.id}" name="${page.number} ${esc(page.name)}"><mxGraphModel grid="0" gridSize="10" guides="1" connect="1" arrows="1" page="1" pageScale="1" pageWidth="${W}" pageHeight="${H}" background="#FFFFFF"><root>${cells.join("\n")}</root></mxGraphModel></diagram>`;
}
if(pages.length!==6||catalog.patterns.length!==11)throw Error("Unexpected publication scope");
const models=pages.map(native);if(problems.length)throw Error(problems.join("\n"));
const xml=`<?xml version="1.0" encoding="UTF-8"?>\n<mxfile host="app.diagrams.net" type="device" compressed="false">${models.join("\n")}</mxfile>\n`;
for(const [n,s] of Object.entries(protectedHashes))if(sha(await fs.readFile(path.join(root,n)))!==s)throw Error(`Protected input changed: ${n}`);
const sources=["resiliency/catalog.json","ownership-and-composition.md","composition-and-lifecycle.md",
  "application-observability.md","implementations/function-stack/main.tf","implementations/web-stack/main.tf",
  "modules/application-observability/variables.tf","modules/private-storage-account/main.tf",
  "patterns/resource-services/main.tf","patterns/resource-services/variables.tf","patterns/resource-services/optional-services.tf"];
for(const n of catalog.patterns.map(p=>p.id))for(const f of ["main.tf","variables.tf"])sources.push(`patterns/${n}/${f}`);
const sourceHashes={};for(const n of new Set(sources))sourceHashes[n]=sha(await fs.readFile(path.join(root,n)));
await fs.writeFile(output,xml);
await fs.writeFile(manifest,JSON.stringify({reviewed_on:"2026-12-17",filename,sha256:sha(xml),page_size:[W,H],size_bytes:Buffer.byteLength(xml),
  aligned_word:{file:wordAudit.output,sha256:wordAudit.output_sha256},protected_inputs:protectedHashes,code_sources:sourceHashes,icon_sources:iconSources,
  pages:pages.map(({items,...m})=>({...m,cells:items.length,edges:items.filter(i=>i.type==="edge").length,icons:items.filter(i=>i.type==="icon").length})),
  limits:"Design alignment and static source review only. No Terraform behavior changes, live deployment, recovery drill, enterprise policy or RPO/RTO guarantee."},null,2)+"\n");
console.log(JSON.stringify({file:output,pages:pages.length,bytes:Buffer.byteLength(xml)}));
