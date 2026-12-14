import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { createHash } from "node:crypto";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "../..");
const output = path.join(root, "Compeer-Module-2.0-Architecture-Comparison.drawio");
const preview = process.env.PREVIEW_DIR ?? "/private/tmp/compeer-architecture-comparison";
const require = createRequire(path.join(process.env.RUNTIME_NODE_MODULES, "package.json"));
const sharp = require("sharp");
let Canvas;
try { ({ Canvas } = require("skia-canvas")); }
catch { ({ Canvas } = createRequire(require.resolve("@oai/artifact-tool"))("skia-canvas")); }
const ctx = new Canvas(1, 1).getContext("2d");
const W = 1600, H = 900, PAGE_COUNT = 15;
const C = {
  ink: "#20302F", muted: "#596967", line: "#CFD8D7", paper: "#FFFFFF",
  green: "#086C5C", greenFill: "#EDF5F2", blue: "#21678D", blueFill: "#EFF5F9",
  amber: "#8A5B0E", amberFill: "#FFF7E7", red: "#A34040", redFill: "#FBEFEF",
  neutral: "#F6F8F8",
};
const kinds = {
  current: [C.greenFill, C.green], external: [C.blueFill, C.blue],
  design: [C.amberFill, C.amber], risk: [C.redFill, C.red],
  neutral: [C.neutral, C.line], white: [C.paper, C.line],
};
const xml = value => String(value).replace(/[&<>"']/g, ch => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&apos;",
})[ch]);
const hash = bytes => createHash("sha256").update(bytes).digest("hex");
const protectedFiles = [
  "Compeer-Module-2.0-Resiliency-Visuals.drawio",
  "Compeer-Module-2.0-Resiliency-Design-refined.docx",
];
const protectedHashes = Object.fromEntries(await Promise.all(protectedFiles.map(async p =>
  [p, hash(await fs.readFile(path.join(root, p)))])));
const catalog = JSON.parse(await fs.readFile(path.join(root, "resiliency/catalog.json"), "utf8"));
const pages = [], problems = [];
let page;

function wrap(value, width, size, bold = false) {
  ctx.font = `${bold ? "bold " : ""}${size}px Arial`;
  return String(value).split("\n").flatMap(paragraph => {
    const lines = [];
    let line = "";
    for (const word of paragraph.split(" ")) {
      if (ctx.measureText(word).width > width) problems.push(`Unbreakable word: ${word}`);
      const next = line ? `${line} ${word}` : word;
      if (line && ctx.measureText(next).width > width) { lines.push(line); line = word; }
      else line = next;
    }
    lines.push(line);
    return lines;
  });
}
function text(id, x, y, w, value, size = 20, color = C.ink, bold = false, options = {}) {
  const lines = wrap(value, w, size, bold);
  const leading = Math.ceil(size * 1.25);
  const item = { type: "text", id, x, y, w, h: leading * lines.length + 3,
    lines, size, color, bold, leading, ...options };
  page.items.push(item);
  return item;
}
function frame(id, x, y, w, h, kind = "neutral", options = {}) {
  const [fill, stroke] = kinds[kind];
  const item = { type: "frame", id, x, y, w, h, fill, stroke,
    kind, dashed: kind === "design", ...options };
  page.items.push(item);
  return item;
}
function box(id, x, y, w, h, title, body = "", kind = "current", options = {}) {
  const item = frame(id, x, y, w, h, kind, options);
  const pad = options.pad ?? 18;
  const titleText = text(`${id}-title`, x + pad, y + pad, w - 2 * pad,
    title, options.titleSize ?? 23, kinds[kind][1] === C.line ? C.ink : kinds[kind][1],
    true, { parent: id });
  if (body) text(`${id}-body`, x + pad, titleText.y + titleText.h + 10, w - 2 * pad,
    body, options.size ?? 19, C.ink, false, { parent: id });
  return item;
}
function line(id, source, target, points, label = "", labelAt = null, kind = "current", options = {}) {
  page.items.push({ type: "edge", id, source, target, points,
    color: kind === "neutral" ? C.muted : kinds[kind][1], dashed: kind === "design", ...options });
  if (label) text(`${id}-label`, labelAt[0], labelAt[1], labelAt[2], label,
    labelAt[3] ?? 17, kinds[kind][1], true);
}
function note(id, y, title, value, kind = "neutral") {
  frame(id, 60, y, 1480, 76, kind);
  text(`${id}-title`, 78, y + 12, 1438, title, 19, kinds[kind][1] === C.line ? C.ink : kinds[kind][1], true, {parent:id});
  text(`${id}-body`, 78, y + 40, 1438, value, 18, C.ink, false, {parent:id});
}
function start(number, name, title, subtitle, view, sources) {
  page = { id: `architecture-${number}`, number, name, title, view, sources, items: [] };
  pages.push(page);
  text("brand", 60, 27, 1250, "COMPEER  /  APPLICATION PATTERNS 2.0  /  COMPARISON EDITION", 15, C.green, true);
  text("counter", 1440, 27, 100, `${number} / ${PAGE_COUNT}`, 17, C.muted, true);
  text("title", 60, 72, 1480, title, 35, C.ink, true);
  text("subtitle", 60, 126, 1480, subtitle, 21, C.muted);
  text("view", 60, 169, 1480, view, 15, C.blue, true);
  frame("footer-rule", 60, 844, 1480, 1, "neutral");
  text("footer", 60, 857, 1480,
    `${number} ${name}   |   Code baseline 152ebe3   |   14 Dec 2026   |   Design explanation, not live recovery certification`, 14, C.muted);
}

// 01: The overview separates reusable source, deployable composition and proof.
start("01", "Start here", "The architecture in one view",
  "Publish reusable building blocks. Compose one application environment. Prove the business service can recover.",
  "COMPOSITION OVERVIEW  /  Arrows mean release or input contracts, not network traffic.",
  ["README.md", "composition-and-lifecycle.md", "ownership-and-composition.md"]);
text("publish-label", 60, 218, 300, "1  PUBLISH", 18, C.green, true);
text("compose-label", 450, 218, 650, "2  COMPOSE", 18, C.green, true);
text("prove-label", 1200, 218, 340, "3  PROVE", 18, C.green, true);
box("catalog", 60, 267, 295, 343, "Versioned catalog",
  "Base service modules\n+ reusable 2.0 patterns\n\nPlatform publishes tested releases.\n\nSource code is not a deployed state.", "neutral", {size:20});
box("foundation", 450, 260, 650, 112, "Foundation + central monitoring",
  "External states publish approved network, DNS and monitoring IDs.", "external", {size:19});
frame("app-root", 450, 443, 650, 207, "current");
text("app-title", 470, 462, 610, "Application / environment root", 24, C.green, true, {parent:"app-root"});
text("app-subtitle", 470, 499, 610, "Pins a release; owns the selected app infrastructure state.", 18, C.muted, false, {parent:"app-root"});
box("dependencies", 470, 551, 267, 77, "Dependencies", "Identity + data services", "white", {titleSize:20,size:17,pad:12,parent:"app-root"});
box("host", 815, 551, 265, 77, "Application host", "Compute + optional telemetry", "white", {titleSize:20,size:17,pad:12,parent:"app-root"});
line("release-input", "catalog", "app-root", [[355,490],[450,490]], "Pinned\nrelease", [365,418,80,16]);
line("foundation-input", "foundation", "app-root", [[775,372],[775,443]], "Approved IDs", [790,395,240,17], "external");
line("peer-output", "dependencies", "host", [[737,589],[815,589]]);
box("delivery", 1200, 267, 340, 158, "Deliver and validate",
  "EE / app team deploys artifacts and verifies the transaction.", "neutral", {size:20});
box("recovery", 1200, 485, 340, 165, "Prove recovery",
  "Zone / region / data-loss scenarios\nApproved RTO / RPO + owners\nMeasured recovery drills", "design", {size:19});
line("consume-app", "app-root", "delivery", [[1100,490],[1150,490],[1150,347],[1200,347]], "", null, "external");
line("exercise-scenarios", "delivery", "recovery", [[1370,425],[1370,485]], "Exercise + accept", [1200,443,160,16], "design");
text("principle", 60, 690, 1480, "One writer per resource or setting. State boundaries follow ownership, permissions and lifecycle.", 23, C.ink, true);
text("navigate", 60, 738, 1480, "Compose 02-04 | Scenarios 05-07 | Lifecycle 08 | Capabilities 09 | Recovery detail 10-13 | Evolution 14-15", 19, C.green, true);
text("scope", 60, 787, 1480, "Solid boundaries describe the code/ownership model. Dashed boxes are additional recovery design, not a deployment switch.", 18, C.muted);

// 02: This is the module call graph, deliberately not the runtime traffic map.
start("02", "Module composition", "Compose peer patterns through explicit contracts",
  "Concrete example: implementations/function-stack. Shared infrastructure is injected, not recreated.",
  "MODULE CALL + VALUE DEPENDENCY VIEW  /  Boxes are modules, not separate Terraform states.",
  ["implementations/function-stack/main.tf", "implementations/function-stack/composition.tf", "patterns/resource-services/main.tf", "patterns/windows-function-app/main.tf"]);
box("external-inputs", 60, 217, 1480, 93, "External owners supply IDs and access",
  "RG + delegated integration subnet + endpoint subnet + shared DNS zones + LAW / AMPLS + approved reused resources", "external", {titleSize:22,size:19,pad:14});
frame("composition-root", 60, 365, 1480, 352, "current");
text("root-title", 80, 380, 1440, "One app/environment deployment root and state", 23, C.green, true, {parent:"composition-root"});
frame("services", 85, 435, 620, 258, "neutral", {parent:"composition-root"});
text("services-title", 103, 449, 580, "patterns/resource-services", 23, C.ink, true, {parent:"services"});
box("service-selection", 105, 493, 580, 80, "Create OR reuse by stable role key",
  "Identity / host storage / vault / configuration", "white", {titleSize:21,size:18,pad:12,parent:"services"});
box("service-children", 105, 605, 580, 80, "New-service endpoint children + selected grants",
  "Reused service endpoints and diagnostics stay with their owner.", "white", {titleSize:19,size:16,pad:10,parent:"services"});
frame("function-pattern", 845, 435, 670, 258, "neutral", {parent:"composition-root"});
text("function-title", 863, 449, 630, "patterns/windows-function-app", 23, C.ink, true, {parent:"function-pattern"});
box("function-base", 865, 493, 630, 80, "Function host + create/reuse plan",
  "Consumes identity and host-storage contracts.", "white", {titleSize:21,size:18,pad:12,parent:"function-pattern"});
box("function-children", 865, 605, 630, 80, "Host endpoint + optional Insights / grants / alerts",
  "Telemetry component, publishing grant and alert each have one writer.", "white", {titleSize:19,size:16,pad:10,parent:"function-pattern"});
line("external-contract", "external-inputs", "composition-root", [[800,310],[800,365]], "Typed inputs", [820,325,250,17], "external");
line("service-to-function", "service-selection", "function-base", [[685,533],[865,533]], "Identity +\nstorage outputs", [715,551,135,16]);
line("services-to-children", "service-selection", "service-children", [[395,573],[395,605]]);
line("function-to-children", "function-base", "function-children", [[1180,573],[1180,605]]);
note("composition-note", 746, "Small modules, visible composition, one selected writer",
  "The stack disables dependency-layer Insights; the host selects telemetry. Base modules remain grouped with the service they implement.");

// 03: Repository, workspace/state, identity and delivery are different boundaries.
start("03", "Ownership and states", "Separate ownership before splitting state",
  "Use one app/environment root by default; split further only for a real permission, lifecycle or blast-radius boundary.",
  "OWNERSHIP VIEW  /  Proposed responsibilities: record real repository, workspace, pipeline and principal IDs for each deployment.",
  ["ownership-and-composition.md", "composition-and-lifecycle.md", "repository-layouts/README.md"]);
const lanes = [
  ["foundation-owner",60,440,"Platform / existing owner","Foundation and shared-service states","VNet / subnets / NSGs / routes\nShared DNS zones and links\nCentral LAW / AMPLS\nExisting vault, storage, identity or plan"],
  ["application-owner",580,440,"Application infrastructure owner","One state per app environment","Host and dedicated app services\nNew endpoints + DNS zone groups\nDeclared child entities / role assignments\nTerraform-owned settings and diagnostics"],
  ["delivery-owner",1100,440,"EE / application delivery","Separate artifact and data workflows","Code, certified images and packages\nSchema / runtime data / secret rotation\nApplication probes and safe rollback\nNo writes to IaC-owned settings maps"],
];
for (const [id,x,w,title,state,body] of lanes) {
  frame(id,x,220,w,350,id==="foundation-owner"?"external":"neutral");
  text(`${id}-heading`,x+20,239,w-40,title,23,C.ink,true,{parent:id});
  text(`${id}-state`,x+20,304,w-40,state,19,C.green,true,{parent:id});
  text(`${id}-scope`,x+20,354,w-40,body,19,C.ink,false,{parent:id});
}
line("state-contract", "foundation-owner", "application-owner", [[500,400],[580,400]], "IDs + owner", [505,335,70,15], "external");
line("delivery-contract", "application-owner", "delivery-owner", [[1020,400],[1100,400]], "Ready for\nrelease", [1027,335,72,15], "external");
box("reuse-rule", 60, 615, 720, 118, "Reuse does not transfer the resource",
  "SQL on a reused server: new databases are still app-owned. Service Bus on a reused namespace: declared entities and grants are app-owned.", "white", {titleSize:22,size:18});
box("authorization", 820, 615, 720, 118, "State and identity are independent controls",
  "One HCP project does not imply one deployment principal. Scope each environment/workflow; share approved outputs, not state-wide access.", "white", {titleSize:22,size:18});
text("setting-owner", 60, 770, 1480, "Assign each role, diagnostic setting, telemetry component and settings map to Terraform OR its named external writer.", 21, C.ink, true);

// 04: Separate runtime traffic from the preceding control-plane arrows.
start("04", "Private connectivity", "Keep private ingress and outbound integration distinct",
  "Function / Web PaaS runs outside the subnet. Private endpoints provide ingress; VNet integration provides egress.",
  "RUNTIME TRAFFIC VIEW  /  Arrows here are network paths, not Terraform dependency or ownership edges.",
  ["patterns/windows-function-app/main.tf", "composition-and-lifecycle.md"]);
frame("vnet", 350, 220, 750, 440, "external");
text("vnet-title", 372, 234, 700, "Foundation-owned VNet and subnet policies", 22, C.blue, true, {parent:"vnet"});
frame("endpoint-subnet", 372, 286, 350, 352, "white", {parent:"vnet"});
text("endpoint-label", 390, 297, 310, "Private endpoint subnet", 20, C.ink, true, {parent:"endpoint-subnet"});
box("client", 60, 345, 230, 128, "Private client", "Approved network + DNS", "neutral", {titleSize:22,size:18,pad:14});
box("host-endpoint", 392, 345, 310, 104, "Host private endpoint", "Application-owned PE + zone group", "current", {titleSize:21,size:17,pad:14,parent:"endpoint-subnet"});
box("paas-host", 1190, 345, 350, 104, "Function / Web host", "Public access disabled", "current", {titleSize:23,size:18,pad:14});
box("integration", 785, 516, 290, 102, "Integration subnet", "Delegated outbound path", "external", {titleSize:21,size:17,pad:14,parent:"vnet"});
box("data-endpoint", 392, 516, 310, 102, "Storage private endpoints", "Selected service subresources", "current", {titleSize:20,size:17,pad:14,parent:"endpoint-subnet"});
box("storage", 60, 516, 230, 102, "Storage service", "Function host example", "neutral", {titleSize:22,size:18,pad:14});
line("inbound-a", "client", "host-endpoint", [[290,398],[392,398]], "1  Inbound", [80,314,190,17]);
line("inbound-b", "host-endpoint", "paas-host", [[702,398],[1190,398]], "Private Link", [865,368,220,17]);
line("outbound-a", "paas-host", "integration", [[1365,449],[1365,567],[1075,567]], "2  Outbound", [1195,528,140,17], "external");
line("outbound-b", "integration", "data-endpoint", [[785,567],[702,567]], "", null, "external");
line("outbound-c", "data-endpoint", "storage", [[392,567],[290,567]], "", null, "external");
text("dns", 60, 700, 1480, "DNS must resolve each private endpoint and be reachable from the app and recovery runners. A resource ID is not connectivity proof.", 20, C.ink, true);
note("network-ownership", 746, "Network and endpoint ownership",
  "Platform owns subnets, NSG/UDR and shared DNS zones/links. Apps own new endpoints and zone groups. Azure creates the endpoint NICs.");

// 05: A selected zonal profile must be assessed at workload level.
start("05", "Zone failure", "Case A: survive a zone failure within one region",
  "Use supported zonal capacity and data protection, then test dependency availability and remaining capacity.",
  "FAILURE-DOMAIN VIEW  /  Conceptual selected profile, not the default topology of every 2.0 pattern.",
  ["resiliency/catalog.json", "patterns/windows-function-app/variables.tf", "patterns/vmss-application/outputs.tf"]);
frame("region",60,220,905,372,"external");
text("region-title",80,235,865,"One Azure region",23,C.blue,true,{parent:"region"});
box("zone-failed",85,290,370,140,"Zone A unavailable","Affected host capacity is lost.\nDo not declare a regional disaster automatically.","risk",{titleSize:23,size:18,parent:"region"});
box("zone-healthy",550,290,390,140,"Zone B / remaining zones","Selected service capacity serves the workload; verify load and dependencies.","current",{titleSize:23,size:18,parent:"region"});
box("zone-data",85,480,855,88,"Zonal data protection is service-specific","Storage ZRS / PostgreSQL HA / SQL selected zones / Cosmos per-region profile","white",{titleSize:22,size:18,pad:14,parent:"region"});
line("remaining-capacity","zone-healthy","zone-data",[[745,430],[745,480]],"Use healthy data path",[505,435,235,17]);
box("profile-selection",1020,220,520,174,"Select before deploying","Function / Web plan zones are opt-in.\nVMSS / AKS / Container Apps / APIM have selected zonal controls; service/SKU/region constraints still apply.","neutral",{titleSize:23,size:19});
box("zone-authority",1020,430,520,162,"Authority and acceptance","Azure performs native service HA where supported. Operators validate transactions, capacity, monitoring and downstream dependencies.","neutral",{titleSize:23,size:19});
text("zone-limit",60,629,1480,"A zonal deployment is not a second region, a clean-data backup or a workload RTO/RPO guarantee.",23,C.ink,true);
note("vmss-timing",694,"VMSS: distinguish detection, health grace and repair grace",
  "Current profile: 15s interval, 3 probes, 600s default health-extension grace; separate automatic-repair grace PT30M. Do not add these into an RTO.");
text("zone-test",60,797,1480,"Drill evidence: detection + service restoration + successful business transaction + actual post-event protection.",19,C.green,true);

// 06: The recovery architecture is shown as a proposal, not deployed capability.
start("06", "Regional outage", "Case B: recover the business service in another region",
  "Choose warm standby, replicas or restore/redeploy from approved targets. Regional DR is not a universal module toggle.",
  "RECOVERY DESIGN VIEW  /  Dashed boundaries require explicit additional design, implementation and drill evidence.",
  ["resiliency/catalog.json", "resiliency/README.md", "scripts/assess_resiliency.py"]);
frame("primary",60,225,500,310,"risk");
text("primary-title",80,243,460,"Primary region unavailable",24,C.red,true,{parent:"primary"});
box("primary-runtime",80,300,460,80,"Fence writes and consumers","Declare scope; authorize any accepted data loss.","white",{titleSize:21,size:17,pad:12,parent:"primary"});
box("primary-data",80,425,460,85,"Primary data (unavailable)","Recovery needs a surviving replica or backup.","white",{titleSize:21,size:17,pad:12,parent:"primary"});
box("regional-routing",610,238,380,115,"Traffic / endpoint handoff","Select routing + DNS. Test pools, retries and credential refresh.","design",{titleSize:21,size:18,pad:13});
frame("recovery-region",1040,225,500,310,"design");
text("recovery-title",1060,243,460,"Explicit recovery-region design",24,C.amber,true,{parent:"recovery-region"});
box("recovery-runtime",1060,300,460,80,"Recreate / warm standby runtime","Second hosts and capacity are additional design.","white",{titleSize:21,size:17,pad:12,parent:"recovery-region"});
box("recovery-data",1060,425,460,85,"Restore or promote selected data","Keep one consistent transaction recovery point.","white",{titleSize:21,size:17,pad:12,parent:"recovery-region"});
line("regional-route","regional-routing","recovery-runtime",[[990,338],[1060,338]],"",null,"design");
line("regional-data-path","primary-data","recovery-data",[[540,467],[1060,467]],"Pre-established replica / backup",[604,430,420,18],"design");
box("native-regional",60,566,470,110,"Selectable native data topology","Cosmos: ordered single-write regions.\nStorage: geo tier selected; default ZRS is regional.","external",{titleSize:21,size:17,pad:13});
box("restore-path",565,566,470,110,"Geo backup is not a hot replica","SQL / PostgreSQL: geo backup defaults.\nRegional replicas / SQL listeners are not provisioned.","neutral",{titleSize:21,size:17,pad:13});
box("message-path",1070,566,470,110,"Messaging is a separate decision","Service Bus data or metadata Geo-DR is not configured. Plan replay and reconciliation.","design",{titleSize:21,size:17,pad:13});
text("regional-sequence",60,690,1480,"Fence / declare  >  recover data  >  restore runtime  >  route + prove the transaction  >  reprotect / fail back",20,C.green,true);
text("reprotect",60,722,1480,"After failover: inspect redundancy + backup health; assign reprotection or time-bound degraded-risk acceptance.",17,C.muted);
note("control-plane",759,"Recovery must work without the failed region's deployment path",
  "Name HCP workspaces, pipeline/VCS, recovery runners, IAM, DNS, state and artifacts; define an approved fallback if that control plane is unavailable.");

// 07: Cyber restore and in-flight message recovery are related but distinct.
start("07", "Data and messages", "Case C: restore clean data and reconcile messages",
  "Replication may copy corruption. The recoverable business transaction spans app, database and queue.",
  "DATA RECOVERY VIEW  /  Backup isolation, data restore and message replay have different owners and mechanisms.",
  ["resiliency/catalog.json", "modules/private-storage-account/main.tf", "patterns/service-bus/main.tf"]);
text("cyber-heading",60,221,700,"CLEAN-DATA RECOVERY",20,C.green,true);
text("messages-heading",850,221,690,"MESSAGE / TRANSACTION RECOVERY",20,C.green,true);
box("corrupted-primary",60,275,290,106,"Corrupted primary","Replica can contain the same damage.","risk",{titleSize:21,size:18,pad:14});
box("isolated-copy",470,275,290,106,"Protected clean point","Separate authorization + supported isolation / immutability.","design",{titleSize:21,size:17,pad:14});
box("restore-clean",60,449,700,128,"Security + data owner: restore into a safe target","Identify clean point; restore; verify keys, identity and access; validate business data before controlled cutover.","neutral",{titleSize:22,size:19});
line("clean-point-to-restore","isolated-copy","restore-clean",[[615,381],[615,449]],"Verified\nclean point",[632,393,128,15],"design");
text("do-not-trust-replica",60,397,410,"Do not restore from an unverified replica.",17,C.red,true);
text("backup-limits",60,615,700,"Current controls include retained database backups and optional eligible-blob PITR. No pattern provisions a complete independently isolated immutable-backup design.",20,C.ink);
box("transaction",850,275,690,106,"Define the acknowledged transaction","Map app commit + database state + outbox/inbox + message acknowledgment.","white",{titleSize:22,size:19,pad:14});
const steps = [
  ["producer",850,"Producer","Persist intent\nOutbox / retry"],
  ["message-bus",1100,"Service Bus","Metadata DR\nis not message DR"],
  ["consumer",1350,"Consumer","Idempotent effects\nDeduplicate"],
];
for (const [id,x,title,body] of steps) box(id,x,449,190,128,title,body,"current",{titleSize:21,size:17,pad:12});
line("producer-to-bus","producer","message-bus",[[1040,513],[1100,513]]);
line("bus-to-consumer","message-bus","consumer",[[1290,513],[1350,513]]);
text("replay-check",850,615,690,"App / messaging operators fence consumers, inspect DLQ and backlog, replay in order where required, and reconcile missing or duplicate effects.",20,C.ink);
note("transaction-rpo",746,"Prove end-to-end RPO, not the largest component RPO",
  "Use commit markers and replay evidence to identify the last complete recoverable transaction. Record actual committed loss; Event Grid is assessed separately.");

// 08: Lifecycle changes are guarded flows, not casual mode flips.
start("08", "Controlled lifecycle", "Change, transfer and retire without duplicate writers",
  "Modules are reusable code; deployed resources have their own lifecycle, data obligations and accountable owner.",
  "LIFECYCLE VIEW  /  Every destructive or ownership-changing plan needs explicit review and retained recovery evidence.",
  ["composition-and-lifecycle.md", "ownership-and-composition.md"]);
const flows = [
  {id:"release",y:260,label:"NORMAL CHANGE",kind:"current",items:[
    ["Pin release","Platform tests + publishes an immutable version."],
    ["Review plan","App IaC owner checks drift, compatibility and replacements."],
    ["Apply infrastructure","Producer inputs first; direct graph orders app resources."],
    ["Release + verify","EE / app workflow verifies probes and the business transaction."],
  ]},
  {id:"transfer",y:461,label:"OWNERSHIP TRANSFER",kind:"external",items:[
    ["Freeze both writers","Both state owners approve the handoff and protected state access."],
    ["Relinquish source","Reviewed removed block with destroy=false; no resource deletion."],
    ["Import destination","Version-supported import + reviewed destination plan."],
    ["Verify one writer","Confirm IDs, settings and no unexpected change before resuming."],
  ]},
  {id:"retire",y:662,label:"RETIREMENT",kind:"neutral",items:[
    ["Approve retention","Data / Security owner approves restore, legal hold and deletion."],
    ["Drain consumers","Stop traffic, jobs and messages; remove dependent access safely."],
    ["Delete owned objects","Follow the reviewed graph. Keep shared infrastructure and retained data."],
    ["Close ownership","Record disposition, evidence and remaining retained-object owners."],
  ]},
];
for (const flow of flows) {
  text(`${flow.id}-label`,60,flow.y-32,1480,flow.label,16,C.green,true);
  flow.items.forEach(([title,body],i)=>{
    const x=60+i*380;
    box(`${flow.id}-${i}`,x,flow.y,340,126,title,body,flow.kind,{titleSize:21,size:18,pad:14});
    if(i)line(`${flow.id}-edge-${i}`,`${flow.id}-${i-1}`,`${flow.id}-${i}`,[[x-40,flow.y+63],[x,flow.y+63]],"",null,flow.kind);
  });
}
text("lifecycle-traps",60,198,1480,"Create -> existing is NOT a transfer. enabled=false / rekeying can destroy. A moved block alone does not transfer between states.",18,C.red,true);
text("recovery-freeze",60,806,1480,"During an incident, protect the promoted topology from routine apply; recover first, then reconcile drift and rehearse failback.",18,C.muted);

// 09: A dense reference is appropriate here, not on the first page.
start("09", "Capability and qualification", "Choose a supported profile, then qualify the workload",
  "The same building blocks do not deliver the same failure behavior. Assess every selected service and dependency.",
  "CAPABILITY REFERENCE  /  C = configured for new resources; S = selectable; N = not provisioned. Reuse requires owner evidence.",
  ["resiliency/catalog.json", "resiliency/validation.md", "scripts/assess_resiliency.py"]);
const columns=[60,330,675,1110,1540];
const rowH=35, tableY=221;
frame("table-head",60,tableY,1480,38,"neutral");
["2.0 pattern","Zone profile","Regional data / runtime","PITR / retained recovery"].forEach((s,i)=>text(`head-${i}`,columns[i]+10,tableY+7,columns[i+1]-columns[i]-20,s,17,C.ink,true,{parent:"table-head"}));
const recoveryShort={
  "resource-services":"S: eligible blobs only", "windows-function-app":"N: host data is external",
  "web-app":"N: application data is external", "vmss-application":"N: external state",
  "aks":"N: PV / application protection", "container-apps":"N: external state",
  "api-management":"N: API / configuration recovery", "azure-sql":"C: 35-day default; Basic <=7 days",
  "cosmos-db":"C: continuous 7/30-day backup", "postgresql":"C: 35-day default; configurable 7-35",
  "service-bus":"N: message replay / reconciliation",
};
const zoneShort={
  "resource-services":"C: storage ZRS", "windows-function-app":"S: plan zones (default off)", "web-app":"S: plan zones (default off)",
  "vmss-application":"C: zonal instances", "aks":"C: zonal pools", "container-apps":"C: new environment",
  "api-management":"C: classic Premium zones", "azure-sql":"S: database zones", "cosmos-db":"C: per-region default",
  "postgresql":"C: zonal HA", "service-bus":"C: service-managed AZ",
};
const regionShort={
  "resource-services":"S: geo Storage; vault service-specific", "windows-function-app":"N: secondary host + routing", "web-app":"N: secondary host + routing",
  "vmss-application":"N: secondary scale set + routing", "aks":"N: second cluster + routing", "container-apps":"N: second environment + routing",
  "api-management":"N: additional region + backend path", "azure-sql":"C: Geo backup; N: replica / listener", "cosmos-db":"S: ordered regions, one write region",
  "postgresql":"C: geo backup; N: regional replica", "service-bus":"N: regional messaging DR",
};
catalog.patterns.forEach((pattern,i)=>{
  const y=tableY+38+i*rowH;
  frame(`row-${i}`,60,y,1480,rowH,i%2?"neutral":"white");
  [pattern.id,zoneShort[pattern.id],regionShort[pattern.id],recoveryShort[pattern.id]].forEach((s,j)=>text(`cell-${i}-${j}`,columns[j]+10,y+7,columns[j+1]-columns[j]-20,s,16,C.ink,j===0,{parent:`row-${i}`}));
});
text("matrix-limit",60,666,1480,"No pattern provisions independently isolated immutable backup. No module output certifies workload RTO/RPO or live recovery.",20,C.red,true);
text("qualification",60,709,1480,"APPROVAL: business tier + actual targets  >  all 13 question dispositions  >  costed design  >  security disposition  >  recovery drill",19,C.green,true);
text("question-groups",60,748,1480,"R01-R03 replication / consistency   |   T01-T04 authority / routing / timing   |   P01-P03 data / messages   |   F01-F03 SKU / cost / dependencies",17,C.ink);
text("cost-and-tier",60,787,1480,"Criticality bands remain proposals, not company policy. Price the workload bill of materials, not a fixed 2x multiplier. Schema 1.1.0 checks evidence completeness only.",17,C.muted);

// 10-13 retain the original publication's deeper recovery qualification views.
start("10", "Replication and RPO", "Measure the recoverable business transaction",
  "RPO is a data-loss objective. Replication settings, a service SLA and an individual component RPO do not prove it.",
  "TRANSACTION + DATA-PROTECTION VIEW  /  Illustrative outbox/inbox model; reconcile all acknowledged dependencies.",
  ["resiliency/catalog.json", "scripts/assess_resiliency.py", "patterns/cosmos-db/main.tf", "modules/private-storage-account/main.tf"]);
box("commit",60,225,450,123,"App + database commit boundary","Persist business intent and outbox state. Record what the application acknowledged.","current",{titleSize:23,size:19});
box("queue-state",575,225,450,123,"Queue and processing state","Verify publish acknowledgment, ordering, sessions, retries and surviving message state.","current",{titleSize:23,size:19});
box("consumer-effect",1090,225,450,123,"Consumer business effect","Use inbox / deduplication and idempotency; reconcile incomplete or duplicate effects.","current",{titleSize:23,size:19});
line("commit-to-queue","commit","queue-state",[[510,287],[575,287]]);
line("queue-to-effect","queue-state","consumer-effect",[[1025,287],[1090,287]]);
box("data-replication",60,395,450,145,"Selected regional replication","Cosmos: ordered single-write regions.\nStorage geo tiers copy asynchronously; ZRS alone has no regional copy.","external",{titleSize:22,size:19});
box("retained-restore",575,395,450,145,"Backup restore is a different path","SQL / PostgreSQL geo backups are not warm replicas. Confirm usable points, restore sequencing and endpoint handoff.","neutral",{titleSize:22,size:19});
box("seed-readiness",1090,395,450,145,"Readiness before acceptance","Prove seed completion, lag, consistency, client behavior and message coverage. Infrastructure creation is insufficient.","neutral",{titleSize:22,size:19});
text("loss-title",60,579,1480,"Potential committed-loss window: establish the last complete recoverable transaction, not max(component RPO).",21,C.ink,true);
frame("loss-window",520,641,630,24,"design");
frame("time-axis",90,677,1420,2,"neutral",{fill:C.muted,stroke:C.muted});
frame("recoverable-tick",520,659,2,42,"current",{fill:C.green,stroke:C.green});
frame("disruption-tick",1150,659,2,42,"risk",{fill:C.red,stroke:C.red});
text("recoverable-label",250,713,650,"Last recoverable committed point\nEvidence: commit markers + seed / lag / backup state",20,C.green);
text("disruption-label",1070,713,470,"Disruption\nReconcile actual committed loss",20,C.red);
text("rpo-proof",60,799,1480,"R01-R03: record native capability, pinned-module selection and measured drill results separately. No fixed loss bound is asserted.",18,C.muted);

start("11", "Recovery orchestration", "Recover the transaction, then restore protection",
  "Measure the elapsed critical path. Some prerequisites run in parallel; detection, authorization and client behavior still take time.",
  "OPERATIONAL VIEW  /  Named owners and evidence at every step; routine Terraform apply is not the incident runbook.",
  ["resiliency/catalog.json", "composition-and-lifecycle.md", "scripts/assess_resiliency.py"]);
const recoveryStages=[
  ["1 Detect / declare","Incident operator\nStart time + scope\nTransaction symptoms"],
  ["2 Authorize / fence","Decision owner\nAccept data-loss risk\nStop competing writers"],
  ["3 Recover data","Data / service owner\nSeed, lag or clean point\nRestore access + keys"],
  ["4 Restore execution","Platform + EE / app\nNetwork, artifacts, capacity\nActivate in safe order"],
  ["5 Route / validate","App + network operators\nDNS, SDK reconnect\nBacklog + transactions"],
  ["6 Reprotect / fail back","Operators + IaC owner\nActual protection\nResync + reviewed drift"],
];
recoveryStages.forEach(([title,body],i)=>{
  const x=60+i*250;
  box(`recovery-${i}`,x,235,230,231,title,body,i===5?"external":"current",{titleSize:21,size:18,pad:14});
  if(i)line(`recovery-edge-${i}`,`recovery-${i-1}`,`recovery-${i}`,[[x-20,350],[x,350]],"",null,i===5?"design":"current");
});
line("failback-reconcile","recovery-5","recovery-2",[[1425,466],[1425,506],[675,506],[675,466]],"Resynchronize + verify protection + reconcile IaC",[760,477,660,15],"external");
text("rto-boundary",60,515,1480,"Measure to the business-approved recovery endpoint (step 5 here); track reprotection and controlled failback separately.",20,C.green,true);
box("recovery-path",60,552,720,131,"Surviving prerequisites","HCP / Azure DevOps, recovery runners, DNS / IAM, state, artifacts, images, keys and quota must be usable without the failed-region deployment path.","neutral",{titleSize:22,size:19});
box("recovery-authority",820,552,720,131,"Authority, endpoint and resulting state","Approve planned versus forced promotion and fencing. Test listeners versus new URLs. Unplanned customer Storage failover leaves LRS until geo is re-enabled.","neutral",{titleSize:22,size:19});
note("protection-acceptance",726,"Normal service is not the same as normal protection",
  "Inspect redundancy, backup retention, IAM and monitoring. Require reprotection owner/evidence or approved degraded risk with a deadline.");

function planningDuration(seconds){
  if(seconds===0)return "zero loss";
  if(seconds<3600)return `<=${seconds/60} min`;
  return `<=${seconds/3600} hour${seconds===3600?"":"s"}`;
}
start("12", "Criticality and governance", "Use proportionate evidence, not identical infrastructure",
  "Illustrative T0-T3 planning bands are proposals, not approved Compeer policy, deployment defaults or recovery guarantees.",
  "QUALIFICATION VIEW  /  Business impact analysis approves the actual failure scenarios, criticality and RTO/RPO targets.",
  ["resiliency/catalog.json", "resiliency/README.md", "scripts/assess_resiliency.py"]);
catalog.criticality_tiers.forEach((tier,i)=>{
  const required=tier.mandatory_question_ids.length;
  box(`criticality-${i}`,60+i*380,228,340,210,`T${i} ${tier.label}`,
    `RTO ${planningDuration(tier.illustrative_rto_seconds)}\nRPO ${planningDuration(tier.illustrative_rpo_seconds)}\n${required===13?"All 13 mandatory":`${required} mandatory; others conditional`}`,
    "design",{titleSize:23,size:20,pad:16});
});
const questions=[
  ["R01-R03","Replication topology\nData loss + consistency\nSeed / secondary readiness"],
  ["T01-T04","Failover authority\nRecovery + endpoint sequence\nDetection / timing limits"],
  ["P01-P03","Usable clean restore points\nCyber-recovery isolation\nMessages and replay"],
  ["F01-F03","SKU / region constraints\nWorkload cost model\nDownstream dependencies"],
];
questions.forEach(([title,body],i)=>box(`question-group-${i}`,60+i*380,489,340,144,title,body,"neutral",{titleSize:22,size:18,pad:15}));
note("applicability",678,"Every question needs a disposition; a lower tier does not waive Security or legal retention",
  "Mandatory N/A needs an approval reference. Conditional N/A still needs scope, rationale, evidence and owner; it does not mandate replication.");
text("tier-approval",60,788,1480,"The schema 1.1.0 tool checks record completeness and recorded targets. Human approvers must verify the evidence and accept actual risks.",18,C.muted);

start("13", "Cost and acceptance", "Price the selected design and name its approvers",
  "Use one non-duplicated workload bill of materials. Regional availability, regional recovery and cyber recovery are separate investments.",
  "FINOPS + ACCEPTANCE VIEW  /  Compare workload quantities, dated rates and recovery scenarios; no universal 2x or 2.5x multiplier.",
  ["resiliency/catalog.json", "resiliency/README.md", "resiliency/validation.md"]);
box("cost-baseline",60,224,440,148,"Regional baseline","Selected host, data, private connectivity, telemetry and service-specific zonal / retention controls.","current",{titleSize:23,size:20});
box("cost-regional",580,224,440,148,"Regional recovery increment","Chosen secondary hosts / data, routing, replication and recovery capacity. Not provisioned automatically.","design",{titleSize:23,size:20});
box("cost-cyber",1100,224,440,148,"Cyber recovery increment","Workload-supported isolated protection, retained clean points and clean-room restore capability.","design",{titleSize:23,size:20});
text("cost-plus-regional",529,282,40,"+",31,C.amber,true);
text("cost-plus-cyber",1049,282,40,"+",31,C.amber,true);
text("cost-increment",60,407,1480,"Incremental cost = selected design cost - approved baseline cost",26,C.green,true);
text("cost-multiplier",60,455,1480,"Multiplier = selected design cost / that same baseline cost (baseline must be > 0)",24,C.green,true);
text("price-basis",60,504,1480,"Use the same period, currency, discounts and tax basis. Record dated rates, volumes, assumptions, steady-state and temporary recovery capacity.",18,C.muted);
const costItems=[
  ["Capacity + licenses","Region, SKU, units and spare capacity"],
  ["Transfer + routing","Replication, egress, DNS / edge"],
  ["Protection + telemetry","Backup, retention, logs, isolated restore"],
  ["Operations + drills","Support effort, rehearsals and recovery surge"],
];
costItems.forEach(([title,body],i)=>box(`cost-item-${i}`,60+i*380,550,340,106,title,body,"neutral",{titleSize:20,size:17,pad:12}));
text("named-approval",60,674,1480,"Named approvals may proceed in parallel; all applicable evidence is required before operational acceptance.",19,C.ink,true);
const acceptance=[
  ["Business","Targets + failure scope"],
  ["Architecture","Topology + dependency owners"],
  ["Security / data","Isolation + retained clean points"],
  ["FinOps","Costed baseline + recovery design"],
  ["Operators + EE","Measured failover + failback"],
];
acceptance.forEach(([title,body],i)=>box(`approver-${i}`,60+i*300,717,280,105,title,body,"white",{titleSize:21,size:17,pad:12}));

start("14", "Five-layer evolution", "Five responsibility layers: current capabilities and planned extensions",
  "These are responsibility layers, not five levels of nested Terraform modules or a requirement for five states.",
  "CURRENT + PROPOSED VIEW  /  Solid = current structure. Dashed = future implementation requiring design, tests and release approval.",
  ["README.md", "composition-and-lifecycle.md", "ownership-and-composition.md", "scripts/assess_resiliency.py"]);
const layers=[
  ["L1 Base resource modules","Expose supported service capabilities and typed configuration.","current"],
  ["L2 Service patterns","Compose secure service-specific infrastructure and selected children.","current"],
  ["L3 Application compositions","Application/environment roots wire dependencies and host patterns.","current"],
  ["L4 Recovery compositions (future)","Reuse callable patterns across reviewed regional deployment roots.","design"],
  ["L5 Recovery qualification","Offline evidence checks exist; live drills and operational acceptance remain open.","external"],
];
layers.forEach(([title,body,kind],i)=>box(`layer-${i}`,60,222+i*115,690,105,title,body,kind,{titleSize:23,size:18,pad:12}));
box("implemented-guards",815,222,725,151,"Implemented today","Service-specific typed inputs and guards already exist, including zonal plan capacity and SQL retention checks. application-observability is a shared helper module, not a new catalog pattern.","neutral",{titleSize:23,size:19});
box("future-contract",815,410,725,168,"Proposed common contract (not implemented)","Criticality, approved targets, selected strategy, secondary region and evidence references could form a design contract. It must not imply a common topology or silently enable unsupported features.","design",{titleSize:23,size:19});
box("future-enforcement",815,614,725,181,"Proposed promotion gates (not implemented)","Add targeted tests / policies for missing or identical secondary regions, unsupported zonal SKUs, ZRS-only regional intent, reused-resource evidence and approved exceptions. RTO/RPO targets are not Terraform guarantees.","design",{titleSize:23,size:19});

start("15", "Optional regional isolation", "Isolate regional state when ownership or recovery requires it",
  "Future example: a critical workload may isolate primary, secondary and global routing workflows. This is optional, not a new default.",
  "PROPOSED STATE-CONTRACT VIEW  /  Arrows carry published output contracts, not runtime traffic or automatic failover triggers.",
  ["composition-and-lifecycle.md", "ownership-and-composition.md", "repository-layouts/README.md"]);
box("surviving-deployment",60,222,1480,83,"Recovery execution must survive the primary-region deployment outage","Use approved output contracts, a surviving runner, artifacts and scoped credentials; do not require a plan of the failed primary root to recover.","external",{titleSize:22,size:18,pad:12});
box("primary-state",60,357,620,165,"payments-prod-primary (illustrative)","Primary regional resources; one named state owner and apply identity. No copies of secondary or global resources.","design",{titleSize:23,size:20});
box("secondary-state",920,357,620,165,"payments-prod-secondary (illustrative)","Recovery-region resources and readiness; independently scoped workflow. No concurrent ownership of primary resources.","design",{titleSize:23,size:20});
box("global-state",530,611,540,118,"payments-prod-global (illustrative)","Owns routing only; consumes approved origin contracts and readiness evidence.","design",{titleSize:22,size:19,pad:14});
line("primary-origin-contract","primary-state","global-state",[[370,522],[370,669],[530,669]],"Origin contract + owner",[60,552,425,18],"design");
line("secondary-origin-contract","secondary-state","global-state",[[1230,522],[1230,669],[1070,669]],"Origin contract + readiness",[1250,550,280,17],"design");
text("state-split-rule",60,755,1480,"Keep coupled multi-region accounts and failover relationships under one named owner. Do not duplicate them across regional states.",19,C.ink,true);
text("state-split-limit",60,795,1480,"Retain one app/environment state when no meaningful split is needed. Recovery workflows require deliberate authorization, not cross-workspace auto-apply.",18,C.muted);

function checkLayouts() {
  for (const s of pages) {
    const byId = new Map(s.items.map(item=>[item.id,item]));
    if(byId.size!==s.items.length)problems.push(`${s.number}: duplicate IDs`);
    for(const item of s.items) {
      if(item.type==="edge") {
        for(const id of [item.source,item.target])if(byId.get(id)?.type!=="frame")problems.push(`${s.number}: missing connector terminal ${id}`);
        if(item.points.some(([x,y])=>x<0||y<0||x>W||y>H))problems.push(`${s.number}: edge outside page ${item.id}`);
        continue;
      }
      if(item.x<0||item.y<0||item.x+item.w>W||item.y+item.h>H)problems.push(`${s.number}: outside canvas ${item.id}`);
      if(item.parent) {
        const parent=byId.get(item.parent);
        if(!parent||item.x<parent.x||item.y<parent.y||item.x+item.w>parent.x+parent.w||item.y+item.h>parent.y+parent.h)
          problems.push(`${s.number}: child overflows ${item.id}`);
      }
    }
    const labels=s.items.filter(item=>item.type==="text").map(item=>{
      ctx.font=`${item.bold?"bold ":""}${item.size}px Arial`;
      return {...item,w:Math.max(...item.lines.map(s=>ctx.measureText(s).width))};
    });
    for(let i=0;i<labels.length;i++)for(let j=i+1;j<labels.length;j++){
      const a=labels[i],b=labels[j];
      if(Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x)>2&&Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y)>2)
        problems.push(`${s.number}: text collision ${a.id} / ${b.id}`);
    }
  }
  if(problems.length)throw new Error(problems.join("\n"));
}
function svg(s) {
  const colors=[...new Set(Object.values(C))];
  const markers=colors.map(color=>`<marker id="arrow-${color.slice(1)}" markerWidth="10" markerHeight="10" refX="9" refY="5" orient="auto" markerUnits="userSpaceOnUse"><path d="M0 0 L10 5 L0 10 Z" fill="${color}"/></marker>`).join("");
  const backgrounds=s.items.filter(o=>o.type==="frame").map(o=>`<rect x="${o.x}" y="${o.y}" width="${o.w}" height="${o.h}" fill="${o.fill}" stroke="${o.stroke}" stroke-width="1.5"${o.dashed?' stroke-dasharray="8 5"':""}/>`).join("");
  const edges=s.items.filter(o=>o.type==="edge").map(o=>`<polyline points="${o.points.map(p=>p.join(",")).join(" ")}" stroke="${o.color}" stroke-width="2" fill="none" marker-end="url(#arrow-${o.color.slice(1)})"${o.dashed?' stroke-dasharray="7 5"':""}/>`).join("");
  const labels=s.items.filter(o=>o.type==="text").map(o=>`${o.background?`<rect x="${o.x-2}" y="${o.y-1}" width="${o.w+4}" height="${o.h+2}" fill="${o.background}"/>`:""}<text x="${o.x}" y="${o.y+o.size}" font-family="Arial,Helvetica,sans-serif" font-size="${o.size}" font-weight="${o.bold?700:400}" fill="${o.color}">${o.lines.map((s,i)=>`<tspan x="${o.x}" dy="${i?o.leading:0}">${xml(s)}</tspan>`).join("")}</text>`).join("");
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><title>${xml(s.title)}</title><desc>${xml(s.view)}</desc><defs>${markers}</defs><rect width="100%" height="100%" fill="white"/>${backgrounds}${edges}${labels}</svg>`;
}
function nativePage(s) {
  const byId=new Map(s.items.map(o=>[o.id,o]));
  const cells=['<mxCell id="0"/>','<mxCell id="1" parent="0"/>'];
  for(const o of s.items) {
    if(o.type==="edge") {
      const a=byId.get(o.source),b=byId.get(o.target),p=o.points[0],q=o.points.at(-1);
      const anchors=`exitX=${(p[0]-a.x)/a.w};exitY=${(p[1]-a.y)/a.h};exitPerimeter=0;entryX=${(q[0]-b.x)/b.w};entryY=${(q[1]-b.y)/b.h};entryPerimeter=0;`;
      const mids=o.points.slice(1,-1).map(([x,y])=>`<mxPoint x="${x}" y="${y}"/>`).join("");
      cells.push(`<mxCell id="${o.id}" value="" edge="1" parent="1" source="${o.source}" target="${o.target}" style="edgeStyle=none;html=0;rounded=0;strokeColor=${o.color};strokeWidth=2;endArrow=block;endFill=1;dashed=${o.dashed?1:0};${anchors}"><mxGeometry relative="1" as="geometry">${mids?`<Array as="points">${mids}</Array>`:""}</mxGeometry></mxCell>`);
      continue;
    }
    let x=o.x,y=o.y;
    if(o.parent){const parent=byId.get(o.parent);x-=parent.x;y-=parent.y;}
    let value="",style;
    if(o.type==="frame")style=`rounded=0;html=0;fillColor=${o.fill};strokeColor=${o.stroke};strokeWidth=1.5;dashed=${o.dashed?1:0};container=1;collapsible=0;recursiveResize=0;`;
    else {
      value=xml(o.lines.join("\n")).replace(/\n/g,"&#xa;");
      style=`text;html=0;whiteSpace=nowrap;overflow=visible;align=left;verticalAlign=top;spacing=0;lineHeight=1.25;fontFamily=Arial;fontSize=${o.size};fontColor=${o.color};fontStyle=${o.bold?1:0};strokeColor=none;fillColor=${o.background??"none"};`;
    }
    cells.push(`<mxCell id="${o.id}" value="${value}" style="${style}" vertex="1" parent="${o.parent??"1"}"><mxGeometry x="${x}" y="${y}" width="${o.w}" height="${o.h}" as="geometry"/></mxCell>`);
  }
  return `<diagram id="${s.id}" name="${s.number} ${xml(s.name)}"><mxGraphModel dx="1600" dy="900" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="0" page="1" pageScale="1" pageWidth="${W}" pageHeight="${H}" math="0" shadow="0"><root>${cells.join("\n")}</root></mxGraphModel></diagram>`;
}

const claims=[
  ["implementations/function-stack/main.tf",["module.services.storage_accounts", "module.services.identities", "application_insights = { enabled = false }"]],
  ["patterns/windows-function-app/main.tf",["module \"plan\"", "module \"endpoint\"", "public_network_access_enabled                  = false"]],
  ["patterns/windows-function-app/variables.tf",["zone_balancing_enabled       = optional(bool, false)"]],
  ["patterns/web-app/variables.tf",["zone_balancing_enabled       = optional(bool, false)"]],
  ["patterns/cosmos-db/main.tf",["multiple_write_locations_enabled      = false"]],
  ["patterns/postgresql/variables.tf",["geo_redundant_backup_enabled = optional(bool, true)"]],
];
for(const [relative,phrases] of claims){
  const content=await fs.readFile(path.join(root,relative),"utf8");
  for(const phrase of phrases)if(!content.replace(/\s+/g," ").includes(phrase.replace(/\s+/g," ")))throw new Error(`Code fact changed: ${relative}: ${phrase}`);
}
if(pages.length!==PAGE_COUNT)throw new Error(`Expected ${PAGE_COUNT} architecture pages`);
if(catalog.patterns.length!==11||catalog.patterns.some(p=>p.live_recovery_verified||p.rto_guarantee_seconds!==null||p.rpo_guarantee_seconds!==null))throw new Error("Catalog scope / qualification changed");
checkLayouts();
await fs.mkdir(preview,{recursive:true});
for(const s of pages){
  const source=svg(s);
  await fs.writeFile(path.join(preview,`page-${s.number}.svg`),source);
  await sharp(Buffer.from(source)).flatten({background:C.paper}).resize(1920,1080).png({palette:true,compressionLevel:9,colours:128,dither:0}).toFile(path.join(preview,`page-${s.number}.png`));
}
const content=`<?xml version="1.0" encoding="UTF-8"?>\n<mxfile host="app.diagrams.net" agent="Compeer architecture comparison" type="device" compressed="false">${pages.map(nativePage).join("\n")}</mxfile>\n`;
await fs.writeFile(output,content);
const sources=[...new Set([...protectedFiles,"resiliency/catalog.json",...pages.flatMap(p=>p.sources),...claims.map(([p])=>p),
  "visual-sources/architecture-comparison/README.md", "visual-sources/architecture-comparison/review-disposition.md",
  "visual-sources/architecture-comparison/build_architecture.mjs", "visual-sources/architecture-comparison/validate_native.mjs",
])];
const sourceFiles=await Promise.all(sources.map(async p=>({path:p,sha256:hash(await fs.readFile(path.join(root,p)))})));
for(const p of protectedFiles)if(hash(await fs.readFile(path.join(root,p)))!==protectedHashes[p])throw new Error(`Protected original changed: ${p}`);
await fs.writeFile(path.join(here,"evidence.json"),JSON.stringify({
  reviewed_on:"2026-12-14",baseline:"152ebe3c9e5191a5e6ddf1d8ab2a7a0418727e38",file:path.basename(output),sha256:hash(content),
  scope:"Combined technical architecture and recovery qualification edition; retains original publication separately. Word, original diagrams/PNGs and Terraform unchanged. Roadmap contracts, recovery compositions and regional state examples are proposed, not implemented. No live validation.",
  renderer:"Shared geometry SVG/Sharp previews; validate_native.mjs separately renders and tests the editable XML offline with the official diagrams.net graph engine.",
  pages:pages.map(p=>({number:p.number,name:p.name,title:p.title,view:p.view,code_sources:p.sources,editable_cells:p.items.length,connected_edges:p.items.filter(o=>o.type==="edge").length})),
  source_files:sourceFiles,
  external_sources:[
    {title:"HashiCorp module composition",url:"https://developer.hashicorp.com/terraform/language/modules/develop/composition"},
    {title:"HashiCorp state refactoring",url:"https://developer.hashicorp.com/terraform/language/state/refactor"},
    {title:"Azure Well-Architected disaster recovery",url:"https://learn.microsoft.com/en-us/azure/well-architected/reliability/disaster-recovery"},
    {title:"App Service private endpoints",url:"https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint"},
    {title:"Storage planned/unplanned failover",url:"https://learn.microsoft.com/en-us/azure/storage/common/storage-disaster-recovery-guidance"},
  ],
},null,2)+"\n");
console.log(JSON.stringify({file:output,pages:pages.length,bytes:Buffer.byteLength(content),preview,protected_originals_unchanged:true}));
