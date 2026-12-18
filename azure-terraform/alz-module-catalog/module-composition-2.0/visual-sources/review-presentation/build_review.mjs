import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { createHash } from "node:crypto";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "../..");
const output = path.join(root, "Compeer-Module-2.0-Architecture-Review.drawio");
const require = createRequire(path.join(process.env.RUNTIME_NODE_MODULES, "package.json"));
let Canvas;
try { ({ Canvas } = require("skia-canvas")); }
catch { ({ Canvas } = createRequire(require.resolve("@oai/artifact-tool"))("skia-canvas")); }
const ctx = new Canvas(1, 1).getContext("2d");
const W = 2000, H = 1125;
const C = { ink: "#203531", muted: "#546763", line: "#CFDAD7", green: "#087461",
  greenFill: "#EDF6F2", blue: "#246B9D", blueFill: "#EEF5FB", amber: "#956408",
  amberFill: "#FFF7E5", red: "#AC4545", redFill: "#FCEEEE", neutral: "#F5F8F7", white: "#FFFFFF" };
const K = { current: [C.greenFill,C.green], choice: [C.blueFill,C.blue],
  design: [C.amberFill,C.amber], proof: [C.redFill,C.red], neutral: [C.neutral,C.line], white: [C.white,C.line] };
const esc = value => String(value).replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&apos;"})[c]);
const hash = value => createHash("sha256").update(value).digest("hex");
try {
  const previous = JSON.parse(await fs.readFile(path.join(here,"evidence.json"),"utf8"));
  if(hash(await fs.readFile(output))!==previous.sha256)
    throw new Error("The Draw.io has edits outside this generator. Preserve/merge them before rebuilding; the output was not overwritten.");
} catch(error) {
  if(error.code!=="ENOENT")throw error;
  const exists=await fs.stat(output).then(()=>true,missing=>{
    if(missing.code==="ENOENT")return false;
    throw missing;
  });
  if(exists)throw new Error("No verified build evidence for the existing Draw.io. Preserve it before creating a new generated baseline; the output was not overwritten.");
}
const protectedNames = ["Compeer-Module-2.0-Architecture-Comparison (1).drawio",
  "Compeer-Module-2.0-Resiliency-Visuals-v3.drawio", "Compeer-Module-2.0-Architecture-Comparison.drawio",
  "Compeer-Module-2.0-Resiliency-Visuals.drawio", "Compeer-Module-2.0-Resiliency-Design-refined.docx"];
const protectedHashes = {};
for (const name of protectedNames) {
  try { protectedHashes[name] = hash(await fs.readFile(path.join(root,name))); }
  catch (error) { if(error.code!=="ENOENT"||!protectedNames.slice(0,2).includes(name))throw error; }
}
const catalog = JSON.parse(await fs.readFile(path.join(root,"resiliency/catalog.json"),"utf8"));
const alignment = JSON.parse(await fs.readFile(path.join(here,"document-alignment.json"),"utf8"));
if(hash(await fs.readFile(path.join(root,alignment.output)))!==alignment.output_sha256)
  throw new Error("The aligned Word changed; reconcile it with the diagrams before rebuilding.");
const glyphs = { network:"Virtual_Networks", dns:"DNS_Zones", logs:"Log_Analytics_Workspaces",
  function:"Function_Apps", aks:"Kubernetes_Services", sql:"SQL_Database", cosmos:"Azure_Cosmos_DB",
  bus:"Service_Bus", vault:"Key_Vaults", subnet:"Subnet", endpoint:"Private_Endpoint",
  storage:"Storage_Accounts", insights:"Application_Insights", alerts:"Alerts", web:"App_Services",
  vmss:"VM_Scale_Sets", containers:"Worker_Container_App", apim:"API_Management_Services",
  postgres:"Azure_Database_PostgreSQL_Server", registry:"Container_Registries" };
const icons = {};
for (const [key,name] of Object.entries(glyphs)) icons[key] = await fs.readFile(path.join(here,"icons",`${name}.svg`),"utf8");
const pages = [], problems = [];
let page;
function text(id,x,y,w,value,size=22,color=C.ink,bold=false,parent=null) {
  ctx.font = `${bold?"bold ":""}${size}px Arial`;
  const lines = String(value).split("\n").flatMap(p => {
    let line = ""; const result = [];
    for(const word of p.split(" ")) {
      if(ctx.measureText(word).width>w) problems.push(`${page.name}: long word ${word}`);
      const next=line?`${line} ${word}`:word;
      if(line && ctx.measureText(next).width>w) {result.push(line);line=word;} else line=next;
    }
    result.push(line);return result;
  });
  const item={type:"text",id,x,y,w,h:Math.ceil(size*1.24)*lines.length+3,lines,size,color,bold,parent};
  page.items.push(item);return item;
}
function frame(id,x,y,w,h,kind="neutral",parent=null) {
  const item={type:"frame",id,x,y,w,h,kind,parent,fill:K[kind][0],stroke:K[kind][1]};page.items.push(item);return item;
}
function icon(id,x,y,key,size=46,parent=null) {
  const item={type:"icon",id,x,y,w:size,h:size,key,parent};page.items.push(item);return item;
}
function box(id,x,y,w,h,title,body="",kind="current",glyph=null,opt={}) {
  frame(id,x,y,w,h,kind,opt.parent??null);
  const pad=opt.pad??18, ix=glyph?62:0;
  if(glyph)icon(`${id}-icon`,x+pad,y+pad,glyph,44,id);
  const t=text(`${id}-title`,x+pad+ix,y+pad,w-2*pad-ix,title,opt.titleSize??24,C.ink,true,id);
  if(body)text(`${id}-body`,x+pad+ix,t.y+t.h+9,w-2*pad-ix,body,opt.size??21,C.ink,false,id);
}
function edge(id,source,target,points,label="",at=null,kind="current") {
  page.items.push({type:"edge",id,source,target,points,color:kind==="neutral"?C.muted:K[kind][1],dashed:kind==="design"});
  if(label)text(`${id}-label`,at[0],at[1],at[2],label,at[3]??18,K[kind][1],true);
}
function heading(id,x,y,w,title) {text(id,x,y,w,title,22,C.green,true);}
function band(id,x,y,w,h,title,body,kind="neutral",opt={}) {box(id,x,y,w,h,title,body,kind,null,{titleSize:22,size:20,pad:16,...opt});}
function reference(id,x,y,w,label,url,parent=null) {
  const item=text(id,x,y,w,label,20,C.blue,true,parent);item.link=url;
}
function start(number,name,title,subtitle,view,sources) {
  page={number,name,title,view,sources,items:[]};pages.push(page);
  text("title",60,34,1740,title,38,C.ink,true);
  text("counter",1860,42,90,`${number} / 10`,19,C.muted,true);
  text("subtitle",60,96,1880,subtitle,23,C.muted);
  text("view",60,143,1880,view,17,C.blue,true);
  frame("header-rule",60,182,1880,1,"neutral");
}
function key(y=199) {
  const labels=[["current","Configured"],["choice","Selectable"],["design","Additional design"],["proof","Drill evidence"]];
  labels.forEach(([kind,label],i)=>{frame(`key-${i}`,1170+i*195,y,180,33,kind);text(`key-text-${i}`,1181+i*195,y+6,160,label,16,C.ink,true,`key-${i}`);});
}

start("01","Overview","Application patterns 2.0: composition and resiliency",
  "Compose one application with clear owners; select protection by failure scenario; prove whole-transaction recovery.",
  "OVERVIEW  |  Blue: platform inputs. Green: app composition. Dashed: added recovery design. Red: evidence. Arrows: input/release contracts.",
  ["README.md","composition-and-lifecycle.md","ownership-and-composition.md","resiliency/catalog.json"]);
heading("publish-heading",60,215,350,"01  Publish reusable code");
heading("compose-heading",480,215,1000,"02  Compose the application environment");
heading("prove-heading",1560,215,380,"03  Deliver and prove");
box("catalog",60,265,335,379,"Versioned module catalog",
  "Base resource modules\n2.0 service patterns\n\nPlatform owns tested, pinned releases and secure, overridable inputs.\n\nSource code is not deployed state.","neutral",null,{size:22});
box("foundation",480,265,1000,117,"Platform foundation + central monitoring",
  "VNet, subnets, NSG/UDR, shared DNS, LAW/AMPLS and approved existing-service IDs.","choice","network",{size:21});
frame("app",480,450,1000,294,"current");
text("app-title",502,470,950,"Application / environment root + its infrastructure state",26,C.green,true,"app");
text("app-owner",502,512,950,"App infrastructure team pins modules, selects profiles and owns new resources.",21,C.ink,false,"app");
box("services",502,566,415,155,"Dependencies","Identity, storage, vault; selected databases and messaging.","white","storage",{parent:"app",size:20});
box("host",1010,566,445,155,"Host + optional telemetry","Function, Web, AKS, VMSS, Containers or APIM; app-owned Insights.","white","function",{parent:"app",size:20});
edge("pin","catalog","app",[[395,560],[480,560]],"Pin release",[400,511,80,16]);
edge("inputs","foundation","app",[[980,382],[980,450]],"Approved IDs + scoped access",[1000,405,440,18],"choice");
edge("wire","services","host",[[917,638],[1010,638]],"Outputs",[923,601,82,17]);
box("delivery",1560,265,380,190,"Engineering / app delivery","Deploy artifacts, schemas and runtime data. Do not overwrite IaC-owned settings.","neutral","registry",{size:21});
box("proof",1560,530,380,214,"Operators + business owners","Approve RTO/RPO, cost and risk. Measure a complete transaction in failover and failback drills.","proof","alerts",{size:21});
edge("deliver","app","delivery",[[1480,488],[1518,488],[1518,360],[1560,360]],"",null,"choice");
edge("qualify","delivery","proof",[[1750,455],[1750,530]],"Exercise + accept",[1562,481,185,18],"proof");
heading("failure-heading",60,773,1880,"Protect against the failure you actually need to survive");
const failures=[
  ["Zone / host loss","Supported zonal capacity + health checks. Function/Web plan zones are opt-in.","current","vmss"],
  ["Regional outage","Secondary runtime + routing + replication or restore. Not a universal DR switch.","design","network"],
  ["Corruption / ransomware","Clean restore point + isolated protection + message reconciliation. Replicas can copy damage.","design","vault"],
  ["Recovery acceptance","Native capability != module selection != measured outcome. Targets are not module guarantees.","proof","alerts"],
];
failures.forEach(([t,b,k,g],i)=>box(`failure-${i}`,60+i*480,815,440,151,t,b,k,g,{titleSize:23,size:20,pad:16}));
text("lifecycle",60,990,1880,"Lifecycle: publish  >  adopt/create or reuse  >  change and drill  >  transfer with import  >  retain/retire",23,C.green,true);
text("principles",60,1030,1880,"One writer per resource/setting. State follows ownership and lifecycle, not leaf modules. Shared resources keep their existing owners.",21,C.ink);
text("review-gate",60,1071,1880,"Review gate: approved tier + RTO/RPO  >  13 questions  >  cost + Security  >  measured drills + accountable acceptance. Live qualification remains open.",21,C.red,true);

start("02","Composition and owners","Compose peers; make ownership and dependencies explicit",
  "Default to one app/environment root. Group service-local children; inject shared services rather than rebuilding them.",
  "MODULE + OWNERSHIP VIEW  |  Blue: external owners/inputs. Green: app root. Arrows: value contracts, not traffic. Modules are not states.",
  ["implementations/function-stack/main.tf","patterns/resource-services/main.tf","patterns/windows-function-app/main.tf","ownership-and-composition.md"]);
box("platform",60,220,440,363,"Platform / existing owners",
  "Foundation and central monitoring states\n\nPublish subnet, DNS, LAW/AMPLS and approved reused-service IDs.\n\nKeep existing endpoint/diagnostic ownership unless explicitly transferred.","choice","network",{size:22});
frame("root",590,220,875,490,"current");
text("root-title",614,240,825,"Application root: implementations/function-stack",25,C.green,true,"root");
box("dependencies",615,300,825,155,"resource-services",
  "Create OR reuse by stable role key: identity, storage, vault. New-service endpoint children and selected grants stay with that service.","white","storage",{parent:"root",size:21});
box("host",615,520,825,162,"windows-function-app",
  "Host + create/reuse plan + inbound endpoint. Consumes identity/storage outputs. Optional Insights, publishing grant and alerts each have one writer.","white","function",{parent:"root",size:21});
edge("external-contract","platform","root",[[500,395],[590,395]],"IDs + rights",[501,330,85,17],"choice");
edge("direct-output","dependencies","host",[[1028,455],[1028,520]],"Direct outputs, not broad module depends_on",[1048,465,370,17]);
box("delivery",1545,220,395,363,"Engineering / app delivery",
  "Artifact pipeline and data workflows\n\nCode/images, migrations, runtime secrets, application probes and rollback.\n\nDo not patch Terraform-owned settings or image fields.","neutral","registry",{size:21});
edge("release-contract","root","delivery",[[1465,610],[1502,610],[1502,394],[1545,394]],"",null,"choice");
band("telemetry-writer",60,610,440,120,"One telemetry component writer","Function stack disables dependency-layer Insights; host selects it.","neutral",{size:18});
band("reuse-children",1545,610,395,120,"Reuse != ownership transfer","Reused SQL server: new DB app-owned. Reused Bus: declared entities app-owned.","neutral",{size:18});
band("contract",60,748,910,129,"A useful dependency contract",
  "Producer owner + versioned output + consumer + access approval + readiness evidence. An ID does not grant IAM or prove connectivity. Avoid full-state access just for an ID.","choice");
band("identity-boundary",1010,748,930,129,"State and identity are separate controls",
  "Same HCP project can group networking and app workspaces; use independently scoped identities. Split state only for ownership, permissions, lifecycle or blast radius.","neutral");
heading("layers",60,913,1880,"Responsibility layers, not five nested modules or five required states");
const layers=[["Base modules","Service capability","current"],["2.0 patterns","Secure composition","current"],["App roots","Wire workload contracts","current"],["Recovery compositions","Future implementation","design"],["Qualification","Offline checks; live drills pending","proof"]];
layers.forEach(([t,b,k],i)=>band(`layer-${i}`,60+i*385,956,340,105,t,b,k,{titleSize:21,size:19}));

start("03","Private connectivity","Separate private ingress, outbound integration and telemetry",
  "Ordinary Function / Web PaaS runs outside the VNet. Only its private endpoints and delegated integration path use subnets.",
  "RUNTIME TRAFFIC VIEW  |  Green: inbound to app. Blue: app egress to dependencies. Dashed: DNS association.",
  ["patterns/windows-function-app/main.tf","composition-and-lifecycle.md","application-observability.md"]);
box("client",60,288,270,166,"Private client","Approved private network and DNS resolution.","neutral",null,{titleSize:25,size:22});
frame("vnet",410,220,860,530,"choice");
icon("vnet-icon",432,238,"network",40,"vnet");text("vnet-title",487,241,750,"Platform-owned VNet: subnets, NSG/UDR",24,C.blue,true,"vnet");
frame("pe-subnet",435,300,450,420,"white","vnet");
text("pe-title",453,314,410,"Private endpoint subnet",23,C.ink,true,"pe-subnet");
box("host-pe",455,375,410,112,"App private endpoint","App owns PE + DNS zone group.","current","endpoint",{parent:"pe-subnet",titleSize:22,size:20,pad:14});
box("data-pe",455,579,410,112,"Dependency endpoints","Storage, vault, Bus or database.","current","endpoint",{parent:"pe-subnet",titleSize:22,size:20,pad:14});
box("integration",940,553,300,137,"Integration subnet","Delegated app egress; not an inbound endpoint.","choice","subnet",{parent:"vnet",titleSize:22,size:19,pad:14});
box("host",1400,375,540,125,"Function / Web App","PaaS host; public access disabled.","current","function",{titleSize:26,size:22});
box("services",1400,579,540,125,"Private dependencies","Azure Storage / Key Vault / selected data.","neutral","storage",{titleSize:25,size:21});
edge("ingress-one","client","host-pe",[[330,421],[455,421]],"Inbound",[336,382,110,19]);
edge("ingress-two","host-pe","host",[[865,421],[1400,421]],"Private Link",[1065,440,225,19]);
edge("egress-one","host","integration",[[1670,500],[1670,530],[1330,530],[1330,621],[1240,621]],"Outbound",[1350,543,180,18],"choice");
edge("egress-two","integration","data-pe",[[940,635],[865,635]],"",null,"choice");
edge("egress-three","data-pe","services",[[660,691],[660,736],[1330,736],[1330,672],[1400,672]],"Service-specific private path",[905,705,390,18],"choice");
box("dns",1400,220,540,135,"Private DNS zones + links","Platform is the one writer; apps own new zone groups.","choice","dns",{titleSize:24,size:20,pad:14});
edge("dns-link","host-pe","dns",[[865,393],[1320,393],[1320,287],[1400,287]],"Zone group",[1110,337,190,17],"design");
band("nic-rule",60,510,270,250,"Endpoint ownership","Azure creates each PE NIC. Network policy belongs to the hosting subnet, not a new NSG per endpoint. Reused-service endpoints stay with their owner.","neutral",{titleSize:22,size:20});
heading("obs",60,790,1880,"Observability: shared destination, app-owned instrumentation and alerts");
box("logs",60,840,560,134,"Central LAW / AMPLS","Platform owns destination and baseline policy.","choice","logs",{size:22});
box("insights",720,840,560,134,"Application Insights (optional)","App creates or reuses a workspace-based component.","current","insights",{titleSize:23,size:21});
box("alerts",1380,840,560,134,"Alerts + publishing grants","App-scoped configuration; one writer per surface.","current","alerts",{titleSize:23,size:21});
edge("telemetry","insights","logs",[[720,907],[620,907]],"Sends to",[625,866,90,16],"choice");
edge("signals","insights","alerts",[[1280,907],[1380,907]],"Signals",[1288,866,85,16]);
text("network-proof",60,1017,1880,"Validate app and recovery-runner DNS, routes, permissions and reachability. Creating an endpoint does not prove the service can be used.",22,C.ink,true);

start("04","Capability matrix","What the 11 patterns configure, expose or leave to design",
  "New resources only. For reused resources, obtain the current configuration and recovery evidence from the existing owner.",
  "C = configured  |  S = selectable  |  N = not provisioned by this pattern  |  No status is a measured RTO/RPO guarantee.",
  ["resiliency/catalog.json","patterns/windows-function-app/variables.tf","patterns/postgresql/variables.tf","patterns/vmss-application/main.tf"]);
const patternIcon={"resource-services":"vault","windows-function-app":"function","web-app":"web","vmss-application":"vmss","aks":"aks","container-apps":"containers","api-management":"apim","azure-sql":"sql","cosmos-db":"cosmos","postgresql":"postgres","service-bus":"bus"};
const short={
  "resource-services":["C  Storage ZRS","S  Geo Storage; vault varies","S  Eligible blob PITR","N  Isolated backup","N  Service runbook; vault: MS","N  Recovery handoff"],
  "windows-function-app":["S  Plan zones (off)","N  Second host + routing","N  Data external to host","N  Isolated backup","N  App/operator runbook","N  Regional hostname"],
  "web-app":["S  Plan zones (off)","N  Second host + routing","N  Data external to host","N  Isolated backup","N  App/operator runbook","N  Regional hostname"],
  "vmss-application":["C  Zonal instances","N  Second scale set","N  Keep state external","N  Isolated backup","N  Regional; C  VM repair","N  Ingress handoff"],
  "aks":["C  Zonal node pools","N  Second cluster","N  PV/app protection","N  Isolated backup","N  Regional runbook","N  Regional ingress"],
  "container-apps":["C  New zonal env","N  Second environment","N  Keep state external","N  Isolated backup","N  Regional runbook","N  Regional origin"],
  "api-management":["C  Classic Premium","N  Additional region","N  API/config recovery","N  Isolated backup","N  Regional runbook","N  Gateway + backend"],
  "azure-sql":["S  DB zones (off)","C  Geo backup; N  replica","C  35d; Basic <=7d","N  Isolated backup","N  Restore/failover runbook","N  Listener/restore handoff"],
  "cosmos-db":["C  Per-region default","S  Ordered, single writer","C  30d default; S 7d","N  Isolated backup","S  Auto if multi-region","C  Account endpoint; test SDK"],
  "postgresql":["C  Zonal HA","C  Geo backup on; N replica","C  35d default; 7-35d","N  Isolated backup","N  Regional restore runbook","N  Restored endpoint"],
  "service-bus":["C  Premium AZ","N  Data/metadata Geo-DR","N  Replay/reconcile","N  Isolated backup","N  Promotion runbook","N  Regional continuity"],
};
const xs=[60,390,625,945,1220,1560,1940];
frame("matrix-head",60,218,1880,48,"neutral");
["Pattern","Zone failure","Regional recovery","PITR / state","Failover authority","Endpoint continuity"].forEach((s,i)=>text(`head-${i}`,xs[i]+10,230,xs[i+1]-xs[i]-20,s,21,C.ink,true,"matrix-head"));
catalog.capability_matrix.forEach((row,i)=>{
  const y=266+i*64;
  frame(`matrix-row-${i}`,60,y,1880,64,i%2?"neutral":"white");
  icon(`pattern-icon-${i}`,70,y+14,patternIcon[row.pattern],36,`matrix-row-${i}`);
  text(`pattern-${i}`,117,y+18,265,row.pattern,21,C.ink,true,`matrix-row-${i}`);
  [0,1,2,4,5].forEach((sourceIndex,j)=>{
    const s=short[row.pattern][sourceIndex];
    const kind=s.startsWith("C")?"current":s.startsWith("S")?"choice":"design";
    frame(`cell-${i}-${sourceIndex}`,xs[j+1]+2,y+2,xs[j+2]-xs[j+1]-4,60,kind,`matrix-row-${i}`);
    text(`cell-text-${i}-${sourceIndex}`,xs[j+1]+10,y+8,xs[j+2]-xs[j+1]-20,s,21,C.ink,false,`cell-${i}-${sourceIndex}`);
  });
});
band("matrix-meaning",60,982,1880,96,"Immutable backup: N for all 11 patterns; independently isolated protection needs additional design",
  "Geo backups are not warm replicas. Retention is not isolation. Authority, routing, client behavior and workload drills still require qualification.","proof",{titleSize:23,size:21,pad:10});
text("service-detail",60,1089,1880,"Detailed record: refined Word section 5 and resiliency/catalog.json retain per-service defaults, SKU limits, endpoint behavior and recovery prerequisites.",21,C.muted);

start("05","Two-region example","Worked example: private Function app with warm standby",
  "Illustrative PaaS extension, not an approved landing-zone DR pattern. Tier 1/2 use requires architecture review under the framework.",
  "CENTRAL US TO EAST US 2  |  Each row is a service relationship, not a separate module/state. There is no single DR option.",
  ["patterns/windows-function-app/main.tf","patterns/cosmos-db/main.tf","patterns/service-bus/main.tf","resiliency/catalog.json"]);
key(200);
box("router",680,246,640,92,"Approved ingress / DNS routing","Network owner approves the recovery route; not provisioned here.","design",null,{titleSize:24,size:20,pad:12});
frame("primary",60,365,825,480,"current");frame("secondary",1115,365,825,480,"design");
text("primary-name",82,382,780,"Central US: primary, serving",26,C.green,true,"primary");
text("secondary-name",1137,382,780,"East US 2: warm standby, additional design",26,C.amber,true,"secondary");
const regionRows=[
  ["host","Function App","Configured: P1v3, 2 workers","Design: second root; consumers initially off","function"],
  ["storage","Host storage","Configured: own storage account, ZRS","Design: distinct account; recover Durable/trigger state","storage"],
  ["vault","Key Vault","Configured: purge protection for a new vault","Design: regional vault, secrets and access ready","vault"],
  ["bus","Service Bus (if selected)","Configured: Premium namespace","Design: Geo-Replication or separate namespace + replay","bus"],
];
regionRows.forEach(([id,t,a,b,g],i)=>{
  const y=430+i*100;
  box(`a-${id}`,82,y,780,90,t,a,"current",g,{parent:"primary",titleSize:22,size:20,pad:12});
  box(`b-${id}`,1137,y,780,90,t,b,"design",g,{parent:"secondary",titleSize:22,size:20,pad:12});
  const label=["Same pinned code; separate resources","Separate account in each region","Secrets/certificates provisioned separately","Messages copy only if explicitly designed"][i];
  edge(`rel-${id}`,`a-${id}`,`b-${id}`,[[862,y+46],[1137,y+46]],label,[887,y+50,225,18],"design");
});
edge("active","router","primary",[[680,292],[472,292],[472,365]],"Active path",[484,323,180,18]);
edge("standby","router","secondary",[[1320,292],[1527,292],[1527,365]],"Switch after readiness + fencing",[1544,320,360,18],"design");
box("cosmos",60,866,1880,99,"Cosmos DB (if selected): ONE multi-region account, ONE Terraform owner",
  "Selectable: ordered regions, one write region and automatic failover when multi-region. Test asynchronous lag, SDK reconnect and consistency. Do not create it in both regional states.","choice","cosmos",{titleSize:23,size:20,pad:12});
band("add",60,981,605,126,"Build and prepare","Second root/workspace, private network/DNS, grants, secrets, artifacts and recovery-region quota.","design",{size:20,pad:12});
band("recover",697,981,605,126,"Fail over deliberately","Declare/fence; verify Tier 0; recover data/messages; activate East US 2; route and test the transaction.","neutral",{size:20,pad:12});
band("prove",1335,981,605,126,"Prove before accepting","Measured RTO and transaction RPO, no double processing, reprotection and rehearsed failback.","proof",{size:20,pad:12});

start("06","Data and messages","Recover one consistent transaction, not isolated components",
  "Replication can copy corruption. RPO must cover app, database and messages acknowledged as one business transaction.",
  "DATA + PROCESSING VIEW  |  Transactional outbox/inbox is illustrative application design, not code the infrastructure patterns deploy.",
  ["resiliency/catalog.json","modules/private-storage-account/main.tf","patterns/service-bus/main.tf","scripts/assess_resiliency.py"]);
box("commit",60,224,560,162,"1  Commit business intent","Application + database commit boundary; record acknowledged intent and outbox state.","current","sql",{size:23});
box("queue",720,224,560,178,"2  Persist message + DLQ state","App/operators own dead-letter alerts, triage and safe replay. Verify acknowledgments, order and backlog.","current","bus",{titleSize:23,size:22});
box("effect",1380,224,560,162,"3  Reconcile consumer effects","Use inbox/deduplication and idempotency. Detect lost and duplicate effects.","current","function",{size:23});
edge("publish","commit","queue",[[620,305],[720,305]]);edge("consume","queue","effect",[[1280,305],[1380,305]]);
band("replica",60,431,605,173,"Replicate for regional availability",
  "Cosmos: ordered, single-write regional copies. Geo Storage: asynchronous copies. ZRS alone has no regional copy. Verify seed completion, lag and consistency.","choice",{size:22});
band("restore",697,431,605,190,"Restore a retained clean point",
  "Storage defaults: versioning, change feed, 30-day soft delete. Optional eligible-blob PITR must be shorter than soft delete. SQL/PostgreSQL geo backup is not a warm replica.","neutral",{size:22});
band("bus-choice",1335,431,605,173,"Separate message data from metadata",
  "Premium Geo-Replication can copy message/state data; metadata Geo-DR does not copy messages. Neither is provisioned by this pattern. Plan replay + deduplication.","design",{size:22});
heading("rpo",60,641,1880,"Establish the last complete recoverable transaction; do not take max(component RPO)");
frame("potential-loss",650,692,620,30,"design");
text("loss-window-label",668,694,580,"Potential committed-loss window",18,C.amber,true,"potential-loss");
frame("axis",100,730,1800,2,"neutral");
frame("recoverable",650,708,3,45,"current");frame("outage",1270,708,3,45,"proof");
text("last-point",300,758,650,"Last recoverable commit\nCommit markers + seed/lag/backup evidence",21,C.green,true);
text("failure-point",1286,758,590,"Disruption\nReconcile acknowledged loss and replay",21,C.red,true);
heading("cyber",60,833,1880,"Corruption / ransomware: establish a clean boundary, then restore safely");
const clean=[["Contain + preserve","Stop bad writes; retain evidence."],["Select clean point","Data owner approves recovery scope."],["Restore in isolation","Security validates clean access."],["Reconcile + reconnect","Replay safely; verify business effects."]];
clean.forEach(([t,b],i)=>{band(`clean-${i}`,60+i*480,879,440,105,t,b,i===2?"design":"neutral",{titleSize:21,size:20});if(i)edge(`clean-edge-${i}`,`clean-${i-1}`,`clean-${i}`,[[60+i*480-40,931],[60+i*480,931]],"",null,"design");});
band("isolation",60,1000,910,110,"PITR / soft delete / purge protection != isolation",
  "Additional design: independently isolated immutable backup; Resource Guard / multi-user authorization where Azure Backup supports them. Security approves locks.","design",{titleSize:21,size:20,pad:10});
band("event-grid",1010,1000,930,110,"Event Grid: assess separately, outside the 2.0 catalog",
  "Check resource type, retries, retention, dead-letter destination, replay and regional routing. An event subscription is not durable cross-region message replication.","neutral",{titleSize:21,size:20,pad:10});
page.items.find(i=>i.id==="queue-title").link="https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-dead-letter-queues";
page.items.find(i=>i.id==="isolation-title").link="https://learn.microsoft.com/en-us/azure/backup/multi-user-authorization";
page.items.find(i=>i.id==="event-grid-title").link="https://learn.microsoft.com/en-us/azure/well-architected/service-guides/azure-event-grid";

start("07","Recovery operations","Restore service, then restore protection and fail back",
  "Incident recovery follows an authorized runbook. Routine Terraform apply must not reverse a promoted topology.",
  "RTO CLOCK: OUTAGE ONSET TO BUSINESS ACCEPTANCE  |  Record declaration-to-acceptance separately; measure the critical path.",
  ["composition-and-lifecycle.md","resiliency/catalog.json","scripts/assess_resiliency.py","patterns/vmss-application/main.tf"]);
const scenarios=[["Zone / host failure","Use supported zones + remaining capacity. Validate dependency health before declaring regional loss.","vmss","current"],["Regional failure","Approve replica promotion or restore; prepare runtime, private routing and client reconnect.","network","design"],["Data corruption / ransomware","Choose a clean point; isolate restore; reconcile messages and business state before traffic.","vault","design"]];
scenarios.forEach(([t,b,g,k],i)=>box(`scenario-${i}`,60+i*640,224,600,153,t,b,k,g,{size:21}));
const steps=[["1  Detect / declare","Incident authority\nOutage onset, scope and decision time"],["2  Authorize / fence","Ops + platform owners\nTier 0 ready; stop competing writers"],["3  Recover data","Data owner\nSeed/lag or clean point + access"],["4  Restore execution","Platform + engineering\nArtifacts, network, quota, secrets"],["5  Route / validate","App + network operators\nBusiness owner accepts transaction"],["6  Reprotect / fail back","Operators + IaC owner\nResync, protection and drift"]];
steps.forEach(([t,b],i)=>{box(`step-${i}`,60+i*320,430,280,200,t,b,i===5?"choice":"current",null,{titleSize:23,size:21,pad:16});if(i)edge(`sequence-${i}`,`step-${i-1}`,`step-${i}`,[[60+i*320-40,530],[60+i*320,530]]);});
edge("failback-loop","step-5","step-2",[[1800,630],[1800,682],[840,682],[840,630]],"FAILBACK: resynchronize, prove protection and reconcile IaC before controlled return",[850,648,930,18],"choice");
band("control-plane",60,724,910,157,"Can recovery survive loss of the deployment path?",
  "Explicitly test HCP Terraform, Azure DevOps/VCS, runner placement, state access, DNS/IAM, artifacts, images and emergency authorization. Use a pre-approved fallback if tooling is unavailable.","choice",{size:22});
band("post-state",1010,724,930,157,"Inspect the actual post-failover protection",
  "Check redundancy, backup/retention, replication lag, IAM and monitoring. Customer unplanned Storage failover leaves LRS until geo is re-enabled. Assign reprotection owner + deadline or approved risk.","proof",{size:22});
band("timing",60,921,910,153,"Name both VMSS timing controls",
  "Application health extension: 15-second interval, 3 probes, default 600-second grace. Automatic repair policy: separate PT30M grace. None is a workload RTO guarantee.","neutral",{size:22});
band("endpoint",1010,921,930,153,"Endpoint continuity is a client behavior test",
  "Stable account/listener names are not the same as immediate recovery. Test new restore URLs, DNS TTL, connection pools, SDK retries, certificate/secret access and success under realistic load.","neutral",{size:22});

start("08","Module lifecycle","Change, transfer and retire with one writer at a time",
  "State boundaries follow permissions, ownership and resource lifecycle. Reuse is not a transfer, and disabling is not a pause.",
  "LIFECYCLE + STATE VIEW  |  Each flow is separately approved; keep retained data and existing/shared resources out of accidental destroys.",
  ["composition-and-lifecycle.md","ownership-and-composition.md","repository-layouts/README.md"]);
const flows=[
  ["normal",232,"ADOPT / CHANGE","current",[["Pin + qualify","Test base modules and patterns as one release."],["Create OR reuse","Approve plan, stable keys and external owner."],["Apply + deliver","IaC first; release artifacts; no duplicate writers."],["Drill + evolve","Upgrade deliberately; rehearse recovery."]]],
  ["transfer",407,"CROSS-STATE OWNERSHIP TRANSFER","choice",[["Freeze writers","Agree source, destination and rollback."],["Release ownership","Source removed { destroy = false }; review plan."],["Import destination","Import same IDs; approve target plan."],["Verify one writer","No destroy/recreate; reconcile access and drift."]]],
  ["retire",582,"RETAIN / RETIRE","neutral",[["Approve retention","Data/Security approve legal hold + recovery."],["Drain dependencies","Stop traffic, jobs and dead-letter backlog safely."],["Delete owned only","Reviewed graph; keep shared/retained objects."],["Close ownership","Record remaining owner and evidence."]]],
];
flows.forEach(([id,y,label,k,items])=>{heading(`${id}-heading`,60,y-31,1880,label);items.forEach(([t,b],i)=>{box(`${id}-${i}`,60+i*480,y,440,120,t,b,k,null,{titleSize:23,size:21,pad:14});if(i)edge(`${id}-edge-${i}`,`${id}-${i-1}`,`${id}-${i}`,[[60+i*480-40,y+60],[60+i*480,y+60]],"",null,k);});});
text("traps",60,729,1880,"Watch plan addresses: enabled=false, removing/rekeying a map or create -> existing may destroy. A moved block alone cannot transfer between states.",22,C.red,true);
band("lifecycle-guards",60,785,910,134,"Scope lifecycle controls; keep changes visible",
  "No blanket ignore_changes: name any external writer. prevent_destroy cannot protect resources removed from configuration; approval still applies.","neutral",{size:22});
band("name-guards",1010,785,930,134,"Names, retained data and backup protection",
  "Globally unique names need migration; no universal create_before_destroy. Security approves irreversible locks and Resource Guard / multi-user authorization.","neutral",{size:22});
page.items.find(i=>i.id==="lifecycle-guards-title").link="https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle";
frame("optional",60,952,1880,115,"design");
text("optional-title",80,966,1840,"Optional regional isolation (proposed only): publish origin + readiness contracts to global routing",22,C.amber,true,"optional");
box("primary-state",80,1007,520,52,"Primary state + scoped identity","","white",null,{parent:"optional",titleSize:22,pad:10});
box("routing-state",740,1007,520,52,"Global routing state + scoped identity","","white",null,{parent:"optional",titleSize:22,pad:10});
box("secondary-state",1400,1007,520,52,"Secondary state + scoped identity","","white",null,{parent:"optional",titleSize:22,pad:10});
edge("primary-origin","primary-state","routing-state",[[600,1033],[740,1033]],"",null,"design");
edge("secondary-origin","secondary-state","routing-state",[[1400,1033],[1260,1033]],"",null,"design");
text("single-account",60,1083,1880,"Proposed, not a new default. Keep a multi-region Cosmos account / failover relationship under one owner. Reuse callable patterns, not execution roots with backends.",19,C.muted);

start("09","Resiliency design","Resiliency: protect, recover and prove the workload",
  "Dedicated resiliency view. Select controls per failure, then prove one recoverable business transaction across all dependencies.",
  "HA != BACKUP != REGIONAL DR  |  Azure capability != pinned-module configuration != measured outcome.",
  ["resiliency/catalog.json","scripts/assess_resiliency.py",alignment.output]);
box("profile",60,224,560,172,"Signed workload DR profile",
  "Tier 0 = shared platform; apps use Tiers 1-3. Business approves RTO/RPO, dr_tier and failure scope.","choice",null,{titleSize:25,size:23});
box("selection",720,224,560,172,"Component design + accountable owners",
  "Map host, data, messages, secrets, private access and Tier 0 dependencies. Approve gaps before build.","neutral",null,{titleSize:24,size:22});
box("proof-contract",1380,224,560,172,"Evidence + business acceptance",
  "Outage-to-acceptance time, consistent committed loss, safe replay, reprotection and planned failback.","proof",null,{titleSize:24,size:22});
edge("profile-to-design","profile","selection",[[620,300],[720,300]]);
edge("design-to-evidence","selection","proof-contract",[[1280,300],[1380,300]],"",null,"proof");
const failureLanes=[
  ["zone","Host / zone failure","vmss","current","Survive within Central US",
    "Supported zones + remaining capacity; healthy data dependencies and private paths.",
    "Select Function/Web plan zones explicitly. A host repair or uptime SLA does not prove workload RTO."],
  ["regional","Regional outage","network","design","Recover in East US 2",
    "Verify shared Tier 0, secondary runtime, replica or restore, regional secrets, routing and client reconnect.",
    "Tier 1/2 PaaS needs an approved architecture. VM Site Recovery is not a PaaS recovery mechanism."],
  ["corruption","Corruption / ransomware","vault","design","Restore clean data, not the damage",
    "Contain bad writers; select a clean point; restore safely; reconcile app/database/queue state and DLQs.",
    "Design isolated immutable protection and separate authorization where supported; replicas can copy corruption."],
];
failureLanes.forEach(([id,title,glyph,kind,aim,controls,limit],i)=>{
  const x=60+i*640;frame(id,x,420,600,380,kind);
  icon(`${id}-icon`,x+20,440,glyph,46,id);
  text(`${id}-title`,x+82,443,498,title,27,C.ink,true,id);
  text(`${id}-aim`,x+20,510,560,aim,24,kind==="current"?C.green:C.amber,true,id);
  text(`${id}-controls`,x+20,560,560,controls,23,C.ink,false,id);
  text(`${id}-limit`,x+20,682,560,limit,22,C.muted,false,id);
});
heading("review-questions",60,832,1880,"Disposition all 13 questions; scope exclusions need evidence and approval for material exceptions");
const questionGroups=[
  ["RPO / replication","R01 Topology + write mode\nR02 Transaction loss + consistency\nR03 Seed / lag / readiness"],
  ["RTO / restoration","T01 Authority + fencing\nT02 Restore + reprotect / failback\nT03 Endpoints; T04 probes / timing"],
  ["Clean data / messages","P01 PITR + retention\nP02 Isolation + delete authority\nP03 Message survival + replay / DLQ"],
  ["Feasibility / dependencies","F01 SKU / region / quota\nF02 Workload cost\nF03 Tier 0, IAM, DNS + deployment path"],
];
questionGroups.forEach(([t,b],i)=>band(`question-group-${i}`,60+i*480,878,440,169,t,b,"neutral",{titleSize:23,size:21,pad:14}));
text("assessment",60,1071,1880,"Framework + signed profile govern. Legacy tool tiers are illustrative, not framework policy; Exit 0 is not approval. See aligned Word sections 1, 4-6.",21,C.red,true);

start("10","Cost and acceptance","Cost the design; accept the workload with evidence",
  "Regional availability, regional recovery and cyber recovery are different investments. Price only the resources selected for this workload.",
  "ACCEPTANCE VIEW  |  Named approvers, supported service profiles, dated quantities/rates, and repeatable recovery evidence.",
  ["resiliency/catalog.json","resiliency/validation.md","resiliency/README.md"]);
box("baseline",60,224,560,140,"Regional baseline","Hosts, data, private connectivity, telemetry and zone/retention controls.","current","storage",{size:22});
box("regional",720,224,560,140,"Regional recovery increment","Secondary runtime/data, routing, replication, quota and recovery surge.","design","network",{size:22});
box("cyber",1380,224,560,140,"Cyber recovery increment","Isolated protection, retained clean points and clean restore environment.","design","vault",{size:22});
text("plus-one",658,278,40,"+",36,C.amber,true);text("plus-two",1318,278,40,"+",36,C.amber,true);
text("cost-formula",60,397,1880,"Incremental cost = selected design - baseline   |   Multiplier = selected design / same baseline (baseline > 0)",25,C.green,true);
text("cost-basis",60,446,1880,"Non-duplicated BOM: capacity/licenses, transfer/egress, routing, backup/retention, telemetry, operations and drills. Use the same period, currency, discounts and tax basis; no universal 2x.",22,C.ink);
heading("approvers",60,533,1880,"Five accountable approvals: all applicable evidence is required, even when reviews run in parallel");
const accept=[["Business","Tier, targets and acceptable loss"],["Architecture","Topology + dependency owners"],["Security / data","Isolation, clean points, residual risk"],["FinOps","Baseline + selected recovery cost"],["Operators / engineering","Measured failover, failback and handover"]];
accept.forEach(([t,b],i)=>band(`approver-${i}`,60+i*385,580,340,124,t,b,"neutral",{titleSize:23,size:22,pad:14}));
band("evidence",60,739,910,142,"Design-level evidence; not live-qualified",
  "Security findings remain open. No live deployment, recovery drill or control-plane outage exercise is evidenced. Test/scanner detail stays in the Word and validation record.","proof",{size:22,pad:14});
band("next",1010,739,930,142,"Before production acceptance",
  "All 13 dispositions; reused-owner evidence; findings resolved/approved; cost, quota and client checks; measured failover/failback.","neutral",{size:22,pad:14});
heading("strategies",60,901,1880,"Framework defaults are proposed; apply the signed profile and record approved departures");
const strategies=[["none / bronze","Redeploy or backup + restore. Persistent data needs service-appropriate protection."],["silver / gold","Cold or warm standby per approved profile. Tags do not configure replication or failover."],["Exception designs","Full-capacity warm standby or active-active needs review. Cosmos stays single-write."]];
strategies.forEach(([t,b],i)=>band(`strategy-${i}`,60+i*640,942,600,138,t,b,"design",{titleSize:23,size:22,pad:14}));
text("word-detail",60,1092,900,`Detailed record: ${alignment.output}`,20,C.muted);
reference("ref-composition",1010,1092,300,"Terraform composition","https://developer.hashicorp.com/terraform/language/modules/develop/composition");
reference("ref-dr",1330,1092,260,"Azure DR strategy","https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery");
reference("ref-lifecycle",1650,1092,290,"Lifecycle guardrails","https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle");

function validateLayout() {
  for(const p of pages) {
    const byId=new Map(p.items.map(i=>[i.id,i]));
    if(byId.size!==p.items.length)problems.push(`${p.name}: duplicate ID`);
    for(const i of p.items) {
      if(i.type==="edge") {
        if(!byId.has(i.source)||!byId.has(i.target))problems.push(`${p.name}: missing terminal ${i.id}`);
        continue;
      }
      if(i.x<0||i.y<0||i.x+i.w>W||i.y+i.h>H)problems.push(`${p.name}: outside page ${i.id}`);
      if(i.parent) {
        const a=byId.get(i.parent);
        if(!a||i.x<a.x||i.y<a.y||i.x+i.w>a.x+a.w||i.y+i.h>a.y+a.h)problems.push(`${p.name}: outside parent ${i.id}`);
        if(i.type==="text"&&i.id.endsWith("-body")&&a&&a.y+a.h-i.y-i.h<8)problems.push(`${p.name}: body needs bottom padding ${i.id}`);
      }
    }
    const labels=p.items.filter(i=>i.type==="text");
    for(let a=0;a<labels.length;a++)for(let b=a+1;b<labels.length;b++) {
      const x=labels[a],y=labels[b];
      ctx.font=`${x.bold?"bold ":""}${x.size}px Arial`;const xw=Math.max(...x.lines.map(t=>ctx.measureText(t).width));
      ctx.font=`${y.bold?"bold ":""}${y.size}px Arial`;const yw=Math.max(...y.lines.map(t=>ctx.measureText(t).width));
      if(Math.min(x.x+xw,y.x+yw)-Math.max(x.x,y.x)>2&&Math.min(x.y+x.h,y.y+y.h)-Math.max(x.y,y.y)>2)problems.push(`${p.name}: text overlap ${x.id}/${y.id}`);
    }
  }
  if(problems.length)throw new Error(problems.join("\n"));
}
function native(p) {
  const byId=new Map(p.items.map(i=>[i.id,i])),cells=['<mxCell id="0"/>','<mxCell id="1" parent="0"/>'];
  for(const i of p.items) {
    if(i.type==="edge") {
      const a=byId.get(i.source),b=byId.get(i.target),f=i.points[0],l=i.points.at(-1);
      const anchors=`exitX=${(f[0]-a.x)/a.w};exitY=${(f[1]-a.y)/a.h};exitPerimeter=0;entryX=${(l[0]-b.x)/b.w};entryY=${(l[1]-b.y)/b.h};entryPerimeter=0;`;
      const mids=i.points.slice(1,-1).map(([x,y])=>`<mxPoint x="${x}" y="${y}"/>`).join("");
      cells.push(`<mxCell id="${i.id}" value="" edge="1" parent="1" source="${i.source}" target="${i.target}" style="edgeStyle=none;rounded=0;strokeColor=${i.color};strokeWidth=2;endArrow=block;endFill=1;dashed=${i.dashed?1:0};${anchors}"><mxGeometry relative="1" as="geometry">${mids?`<Array as="points">${mids}</Array>`:""}</mxGeometry></mxCell>`);continue;
    }
    const parent=byId.get(i.parent),x=i.x-(parent?.x??0),y=i.y-(parent?.y??0);
    let value="",style;
    if(i.type==="frame")style=`rounded=0;fillColor=${i.fill};strokeColor=${i.stroke};strokeWidth=1.2;dashed=${i.kind==="design"?1:0};container=1;collapsible=0;recursiveResize=0;`;
    if(i.type==="icon")style=`shape=image;aspect=fixed;imageAspect=1;image=data:image/svg+xml,${encodeURIComponent(icons[i.key])};`;
    if(i.type==="text") {value=esc(i.lines.join("\n")).replace(/\n/g,"&#xa;");style=`text;html=0;whiteSpace=nowrap;overflow=visible;align=left;verticalAlign=top;spacing=0;lineHeight=1.24;fontFamily=Arial;fontSize=${i.size};fontColor=${i.color};fontStyle=${i.bold?1:0};strokeColor=none;fillColor=none;`;}
    const cell=`<mxCell id="${i.id}" value="${value}" style="${esc(style)}" vertex="1" parent="${i.parent??"1"}"><mxGeometry x="${x}" y="${y}" width="${i.w}" height="${i.h}" as="geometry"/></mxCell>`;
    cells.push(i.link?`<object id="${i.id}" label="${value}" link="${esc(i.link)}">${cell.replace(` id="${i.id}"`,"").replace(` value="${value}"`,"")}</object>`:cell);
  }
  return `<diagram id="review-${p.number}" name="${p.number} ${esc(p.name)}"><mxGraphModel grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" page="1" pageScale="1" pageWidth="${W}" pageHeight="${H}" background="#FFFFFF"><root>${cells.join("\n")}</root></mxGraphModel></diagram>`;
}
if(pages.length!==10||catalog.patterns.length!==11)throw new Error("Publication/catalog scope changed");
validateLayout();
const content=`<?xml version="1.0" encoding="UTF-8"?>\n<mxfile host="app.diagrams.net" agent="Compeer architecture review" type="device" compressed="false">${pages.map(native).join("\n")}</mxfile>\n`;
await fs.writeFile(output,content);
for(const [name,sha] of Object.entries(protectedHashes))if(hash(await fs.readFile(path.join(root,name)))!==sha)throw new Error(`Input changed: ${name}`);
const sources=[...new Set(pages.flatMap(p=>p.sources))];
const sourceHashes={};for(const name of sources)sourceHashes[name]=hash(await fs.readFile(path.join(root,name)));
await fs.writeFile(path.join(here,"evidence.json"),JSON.stringify({reviewed_on:"2026-12-16",implementation_baseline:"152ebe3",file:path.basename(output),sha256:hash(content),size_bytes:Buffer.byteLength(content),page_size:[W,H],
  aligned_word:{file:alignment.output,sha256:alignment.output_sha256},framework_source:{path:alignment.framework,sha256:alignment.framework_sha256},
  protected_inputs:protectedHashes,code_sources:sourceHashes,icons:{source:"Same Azure SVG asset paths referenced in user-provided v3; retrieved from app.diagrams.net and embedded unchanged",terms:"https://learn.microsoft.com/en-us/azure/architecture/icons/"},
  pages:pages.map(p=>({number:p.number,name:p.name,title:p.title,sources:p.sources,editable_cells:p.items.length,icons:p.items.filter(i=>i.type==="icon").length,connected_edges:p.items.filter(i=>i.type==="edge").length})),
  limitations:"Document/diagram alignment only. No Terraform or assessment-policy migration, deployment, live recovery verification or framework policy approval. Legacy illustrative tool tiers are not used as enterprise classification."},null,2)+"\n");
console.log(JSON.stringify({file:output,pages:pages.length,bytes:Buffer.byteLength(content),inputs_unchanged:true}));
