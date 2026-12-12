import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { createHash } from "node:crypto";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.dirname(here);
const catalog=JSON.parse(await fs.readFile(path.join(root,"resiliency/catalog.json"),"utf8"));
const require = process.env.RUNTIME_NODE_MODULES
  ? createRequire(path.join(process.env.RUNTIME_NODE_MODULES, "package.json"))
  : createRequire(import.meta.url);
const sharp = require("sharp");
let Canvas;
try {
  ({ Canvas } = require("skia-canvas"));
} catch {
  ({ Canvas } = createRequire(require.resolve("@oai/artifact-tool"))("skia-canvas"));
}
const measure = new Canvas(1, 1).getContext("2d");
const W = 1800;
const H = 1360;
const C = {
  ink: "#20312F", muted: "#566965", line: "#CEDBD8", white: "#FFFFFF",
  green: "#006A59", greenLight: "#EDF6F2", blue: "#17689A", blueLight: "#EEF5FA",
  amber: "#8B5A00", amberLight: "#FFF6DF", red: "#A33B3B", redLight: "#FBEFEF",
  neutral: "#F5F7F7", purple: "#715184", purpleLight: "#F4EFF7",
};
const palettes = {
  managed: [C.greenLight, C.green], optional: [C.blueLight, C.blue],
  design: [C.amberLight, C.amber], gate: [C.redLight, C.red],
  neutral: [C.neutral, C.line], delivery: [C.purpleLight, C.purple],
};
const xml = s => String(s).replace(/[&<>"']/g, c => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&apos;",
})[c]);
const slug = s => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const drawings = [];
const layoutIssues = [];
let scene;

function wrap(value, width, size, bold = false) {
  measure.font = `${bold ? "bold " : ""}${size}px Arial`;
  return (Array.isArray(value) ? value : String(value).split("\n")).flatMap(line => {
    const result = [];
    let current = "";
    for (const word of line.split(" ")) {
      const next = current ? `${current} ${word}` : word;
      if (current && measure.measureText(next).width > width - 1) {
        result.push(current);
        current = word;
      } else current = next;
    }
    result.push(current);
    return result;
  });
}

function rect(id, x, y, w, h, kind = "neutral", extra = {}) {
  const [fill, stroke] = palettes[kind];
  scene.items.push({type: "rect", id, x, y, w, h, fill, stroke,
    dashed: ["optional", "design"].includes(kind), kind, ...extra});
  return id;
}

function text(id, x, y, w, value, size = 24, color = C.ink, bold = false, extra = {}) {
  const lines = wrap(value, w, size, bold);
  const leading = extra.leading ?? Math.round(size * 1.32);
  const h = lines.length * leading;
  measure.font = `${bold ? "bold " : ""}${size}px Arial`;
  for (const line of lines) {
    if (measure.measureText(line).width > w - 1) {
      layoutIssues.push(`${scene.id}/${id}: line does not fit ${w}px: ${line}`);
    }
  }
  if (x < 0 || y < 0 || x + w > W || y + h > H) throw new Error(`Outside canvas: ${id}`);
  scene.items.push({type: "text", id, x, y, w, h, lines, size, leading, color, bold, ...extra});
  return id;
}

function box(id, x, y, w, h, title, lines = [], kind = "managed", extra = {}) {
  rect(id, x, y, w, h, kind);
  const pad = extra.pad ?? 22;
  const size = extra.size ?? 23;
  const titleSize = extra.titleSize ?? 27;
  const titleLines = wrap(title, w - 2 * pad, titleSize, true);
  const ty = y + pad;
  text(`${id}-title`, x + pad, ty, w - 2 * pad, titleLines, titleSize,
    extra.titleColor ?? (palettes[kind][1] === C.line ? C.ink : palettes[kind][1]), true, {parent: id});
  const by = ty + titleLines.length * Math.round(titleSize * 1.32) + 13;
  if (lines.length) {
    const lh = Math.round(size * 1.32);
    const bodyLines = wrap(lines, w - 2 * pad, size);
    if (by + bodyLines.length * lh > y + h - 14) layoutIssues.push(`${scene.id}: box too short ${id}: needs ${by + bodyLines.length * lh - y + 14}px; has ${h}px`);
    text(`${id}-body`, x + pad, by, w - 2 * pad, bodyLines, size, C.ink, false, {parent: id});
  }
  return id;
}

function edge(id, points, label = "", kind = "managed", options = {}) {
  scene.items.push({type: "edge", id, points, color: palettes[kind][1],
    dashed: ["optional", "design"].includes(kind), ...options});
  if (label) {
    const {x, y, w = 340, size = 21} = options.label;
    text(`${id}-label`, x, y, w, label, size, palettes[kind][1], true,
      {background: C.white, leading: Math.round(size * 1.3)});
  }
}

function header(number, id, title, subtitle, sections) {
  scene = {id, number, title, sections, items: []};
  drawings.push(scene);
  rect("canvas", 0, 0, W, H, "neutral", {fill: C.white, stroke: "none"});
  text("brand", 60, 30, 1320, "COMPEER FINANCIAL   /   APPLICATION PATTERNS 2.0", 19, C.green, true);
  text("number", 1580, 30, 160, `${number} / 06`, 20, C.muted, true, {align: "right"});
  text("title", 60, 78, 1680, title, 43, C.ink, true);
  text("subtitle", 60, 143, 1680, subtitle, 25, C.muted);
}

function legend(y = 203) {
  const entries = [
    ["managed", "Configured boundary / capability"], ["optional", "Supported selection; not default"],
    ["design", "Separate design / not provisioned"], ["gate", "Evidence or approval required"],
  ];
  entries.forEach(([kind, label], i) => {
    const x = 60 + i * 432;
    rect(`legend-${i}`, x, y + 4, 20, 20, kind);
    text(`legend-text-${i}`, x + 30, y, 393, label, 19, C.muted);
  });
}

function footer(source) {
  rect("footer-rule", 60, 1262, 1680, 2, "neutral", {fill: C.line, stroke: "none"});
  text("footer-sections", 60, 1280, 1680,
    `Refined Word: ${scene.sections}    |    Review baseline 99515d8 + corrections    |    Reviewed 12 December 2026`, 18, C.muted);
  text("footer-source", 60, 1310, 1680, source, 17, C.muted);
}

// 01: Owner boundaries are separate from the module call tree.
header("01", "enterprise-overview", "Enterprise ownership and dependency map",
  "One writer per resource or setting. The catalogue supplies modules; it is not another deployed state.", "1.0, 2.0, 5.0, 7.0");
legend();
box("foundation", 60, 270, 520, 200, "Platform foundation state", [
  "RG, VNet, subnets and delegation", "Subnet NSGs/routes; shared DNS zones/links", "Publishes approved resource IDs",
]);
box("monitoring", 620, 270, 520, 200, "Platform monitoring state", [
  "Central Log Analytics workspace", "AMPLS and existing action groups", "Publishes approved monitoring IDs",
]);
box("existing", 1180, 270, 560, 200, "Existing resource owner", [
  "Shared plan, vault, storage or identity", "Owns the existing object's lifecycle", "Reuse does not transfer ownership",
], "neutral");
rect("app-state", 60, 575, 1080, 385, "managed", {fill: "#FAFCFB"});
text("app-state-title", 84, 597, 1030, "Application infrastructure state / environment root", 28, C.green, true);
text("app-state-version", 84, 638, 1020, "Named HCP workspace / pipeline owners; pins release and composes once", 22, C.muted);
box("services", 84, 703, 310, 208, ["resource-services"], [
  "Selected identities and data", "Create OR reuse inputs", "New service endpoints",
], "managed", {titleSize: 25, size: 22});
box("host", 434, 703, 310, 208, "Application host", [
  "Host + selected plan", "Host private endpoint", "Single-writer settings",
], "managed", {titleSize: 25, size: 22});
box("insights", 784, 703, 332, 208, "Optional observability", [
  "Create OR reuse Insights", "Declared grants and alerts", "Central LAW stays external",
], "optional", {titleSize: 25, size: 21});
edge("foundation-to-root", [[320,470],[320,555]], "Subnet / DNS / RG IDs", "managed", {source:"foundation",target:"app-state",label:{x:66,y:501,w:350}});
edge("monitoring-to-root", [[900,470],[900,555]], "LAW / AMPLS / action group IDs", "managed", {source:"monitoring",target:"app-state",label:{x:770,y:501,w:410}});
edge("services-to-host", [[394,805],[434,805]], "", "managed", {source:"services",target:"host"});
edge("existing-to-root", [[1440,470],[1440,528],[1175,528],[1175,790],[1140,790]], "Typed reuse contracts", "optional", {source:"existing",target:"app-state",label:{x:1230,y:489,w:390}});
box("delivery", 1230, 575, 510, 180, "EE and application delivery", [
  "Code, APIs, packages and certified VM images", "Deploy after IAM, network and readiness gates", "No competing writes to IaC-owned settings",
], "delivery", {titleSize:26,size:21});
box("operations", 1230, 785, 510, 175, "Named incident operators", [
  "Authorize, fence, recover, route and validate", "Exercise failback and reconcile approved drift", "Runbooks are not routine Terraform apply",
], "delivery", {titleSize:26,size:21});
box("beyond", 60, 1015, 1080, 182, "Workload recovery design beyond most regional patterns", [
  "Secondary hosts, traffic failover and isolated backups require separate composition.",
  "Cosmos regional data and geo Storage are supported selections, not app-wide DR.",
], "design", {titleSize:27,size:24});
box("acceptance", 1230, 1015, 510, 182, "Accountable acceptance", [
  "Business targets + architecture + Security", "FinOps cost approval + operator drill evidence", "Named workspace/pipeline owners still required",
], "gate", {titleSize:26,size:21});
footer("Sources: composition-and-lifecycle.md; function-stack; resource-services; application-observability. Links and hashes in visual-sources/README.md.");

// 02: A concrete Function stack preserves screenshot groupings without duplicate owners.
header("02", "composition-lifecycle", "Compose small modules; preserve clear lifecycles",
  "Concrete Function stack: direct outputs connect peer patterns, while base-module children remain grouped.", "2.0-3.0");
legend();
box("network", 60, 273, 450, 245, "Foundation / network owner", [
  "VNet + delegated integration subnet", "Endpoint subnet + subnet NSG/UDR", "Shared private DNS zones and links", "Apply once; publish approved IDs",
], "managed", {size:22});
box("reuse", 60, 560, 450, 205, "Reuse branch", [
  "Existing service and owner are explicit", "No matching create resource here", "No dependency PE/diagnostics takeover",
], "optional", {size:22});
rect("root", 610, 273, 1130, 492, "managed", {fill:"#FAFCFB"});
text("root-label", 634, 292, 1085, "implementations/function-stack / one app-environment root", 27, C.green, true);
rect("services-boundary", 634, 350, 475, 315, "neutral");
text("services-label", 655, 367, 430, "patterns/resource-services", 25, C.ink, true);
box("identity-storage", 655, 415, 430, 100, "Identity + storage / vault / config", ["Created or reused independently by role"], "managed", {titleSize:23,size:21,pad:15});
box("service-pe", 655, 552, 430, 100, "Service private endpoint children", ["Only for selected newly created services"], "managed", {titleSize:23,size:20,pad:12});
edge("service-pe-edge", [[866,515],[866,552]], "", "managed", {source:"identity-storage",target:"service-pe"});
rect("host-boundary", 1205, 350, 510, 315, "neutral");
text("host-label", 1224, 367, 470, "patterns/windows-function-app", 25, C.ink, true);
box("plan-host", 1224, 415, 470, 110, "Function host + create/reuse plan", ["Consumes UAMI + host-storage outputs"], "managed", {titleSize:24,size:21,pad:15});
box("host-children", 1224, 552, 470, 100, "Host PE + optional Insights + grants", ["Each role / component / alert has one writer"], "managed", {titleSize:23,size:20,pad:12});
edge("host-child-edge", [[1460,525],[1460,552]], "", "managed", {source:"plan-host",target:"host-children"});
edge("typed-ids", [[1085,465],[1224,465]], "", "managed", {source:"identity-storage",target:"plan-host"});
text("id-label", 1108, 490, 95, ["typed", "outputs"], 19, C.green, true);
edge("net-inputs", [[510,389],[610,389]], "", "managed", {source:"network",target:"root"});
text("network-input-label", 518, 420, 88, ["IDs", "only"], 19, C.green, true);
edge("reuse-inputs", [[510,660],[610,660]], "", "optional", {source:"reuse",target:"root"});
text("root-note", 634, 689, 1085, [
  "Dependency-layer Insights is disabled; the host selects the telemetry component writer.",
  "Azure creates PE NICs. Applications own zone groups; platform retains zones/links.",
], 22, C.muted);
text("screenshot-note", 60, 803, 1680,
  "Keep the screenshot's service groupings; do not add a NIC/NSG per endpoint or a second application-owned VNet.", 24, C.ink, true);
text("lifecycle-title", 60, 866, 1680, "CONTROLLED LIFECYCLE   /   State splits follow owner, permission and lifecycle boundaries, not every leaf module", 22, C.green, true);
const phases = [
  ["Publish", "Platform", "Immutable versions", "Tested contracts"],
  ["Compose", "App IaC owner", "Pin release + modes", "Wire typed outputs"],
  ["Provision", "Producer then app", "Review replacements", "Verify IAM / DNS"],
  ["Deliver", "EE / application", "Release artifacts", "Verify transactions"],
  ["Upgrade / recover", "IaC + operators", "Migrate / fail back", "Reconcile drift"],
  ["Transfer", "Both state owners", "Freeze; no destroy", "Import; one writer"],
  ["Retire", "Owning team", "Drain; honor retention", "Keep shared objects"],
];
phases.forEach((p,i) => {
  const x = 60 + i*243;
  box(`phase-${i}`, x, 920, 222, 185, p[0], p.slice(1), i===3?"delivery":"neutral", {titleSize:23,size:19,pad:14});
  if (i<6) edge(`phase-edge-${i}`, [[x+222,1003],[x+243,1003]], "", "managed");
});
box("lifecycle-warning", 60, 1130, 1680, 110, "Create -> existing is not state transfer; enabled=false or rekeying is not a pause switch.",
  ["Review destroy/replacement plans. Cross-state transfer needs source relinquish without destroy and destination import."], "gate", {titleSize:25,size:23,pad:13});
footer("Sources: implementations/function-stack/main.tf + composition.tf; patterns/resource-services; ownership-and-composition.md; HashiCorp module composition.");

// 03: Avoid equating synchronous zonal durability with end-to-end regional RPO.
header("03", "replication-rpo", "Replication topology determines the recovery point",
  "Select data coverage and consistency first; distinguish a regional copy from a new-resource restore.", "4.1 R01-R03, 5.2");
legend();
text("primary-label", 410, 267, 480, "PRIMARY REGION", 24, C.green, true);
text("secondary-label", 1170, 267, 540, "SECONDARY REGION / RECOVERY TARGET", 24, C.blue, true);
box("cosmos-label", 60, 330, 285, 145, "Cosmos DB", ["Optional ordered regions", "One write region"], "optional", {titleSize:25,size:21});
box("cosmos-primary", 410, 330, 405, 145, "Primary write region", ["Session / Eventual /", "ConsistentPrefix profiles"], "managed", {titleSize:26,size:23});
box("cosmos-secondary", 1170, 330, 570, 145, "Configured secondary read region(s)", ["Automatic failover when multiple regions selected", "Seed, lag, SDK behavior and data loss need tests"], "optional", {titleSize:26,size:22});
edge("cosmos-repl", [[815,399],[1170,399]], ["Regional replication", "Not a multi-write profile"], "optional", {source:"cosmos-primary",target:"cosmos-secondary",label:{x:846,y:333,w:310,size:21}});
box("storage-label", 60, 525, 285, 170, "Azure Storage", ["Default: ZRS", "No regional copy by default"], "managed", {titleSize:25,size:20});
box("storage-primary", 410, 525, 405, 155, "Zonal durability in primary", ["ZRS copies within the region", "Geo tier is an explicit selection"], "managed", {titleSize:25,size:22});
box("storage-secondary", 1170, 525, 570, 155, "Geo copy only when tier selected", ["GRS / GZRS families: asynchronous regional copy", "Supported read-access variants differ"], "optional", {titleSize:26,size:23});
edge("storage-repl", [[815,600],[1170,600]], ["Asynchronous", "Potential committed-write loss"], "optional", {source:"storage-primary",target:"storage-secondary",label:{x:840,y:535,w:325,size:21}});
box("db-label", 60, 730, 285, 155, "SQL / PostgreSQL", ["Backup and HA controls", "are service / tier specific"], "managed", {titleSize:25,size:21});
box("db-primary", 410, 730, 405, 175, "Configured database protection", ["PostgreSQL: synchronous zonal HA", "SQL: zone redundancy is selectable"], "managed", {titleSize:24,size:21});
box("db-restore", 1170, 730, 570, 155, "Backup restore is not a hot replica", ["Geo restore depends on the selected backup profile", "Regional replicas / SQL failover groups not created"], "design", {titleSize:26,size:22});
edge("db-restore-edge", [[815,803],[1170,803]], ["Recovery procedure", "New resource / endpoint"], "design", {source:"db-primary",target:"db-restore",label:{x:843,y:738,w:318,size:21}});
text("rpo-title", 60, 945, 1680, "MEASURE COMMITTED DATA, NOT JUST THE REPLICATION SETTING", 23, C.ink, true);
edge("time", [[90,1055],[1710,1055]], "", "neutral", {color:C.muted});
rect("recoverable-tick", 675, 1035, 3, 40, "neutral", {fill:C.green,stroke:"none"});
rect("outage-tick", 1330, 1035, 3, 40, "neutral", {fill:C.red,stroke:"none"});
rect("loss-window", 680, 1020, 650, 20, "design", {stroke:"none"});
text("last-point", 410, 1088, 550, ["Last recoverable committed point", "Confirm seed / lag / backup evidence"], 23, C.green);
text("outage", 1250, 1088, 430, ["Disruption", "Reconcile actual committed loss"], 23, C.red);
text("risk-label", 760, 976, 580, "Potential loss window - no fixed bound asserted", 22, C.amber, true);
text("rpo-warning", 60, 1170, 1680, [
  "Reconcile acknowledged app + database + queue transactions at one consistent recovery point; no component-max shortcut.",
  "Targets and measured results remain separate. Catalogue guarantees are unspecified and live recovery is unverified.",
], 23, C.ink, true);
footer("Sources: patterns/cosmos-db; private-storage-account; SQL/PostgreSQL patterns; Microsoft Storage redundancy. See evidence.json for exact source hashes.");

// 04: Failback is shown outside the elapsed outage-recovery clock.
header("04", "outage-recovery-rto", "Recover the business transaction, then fail back safely",
  "Elapsed recovery follows the critical path. Parallel checks, client behavior and decision delays still matter.", "4.1 T01-T04, 5.4, 6.0");
text("clock", 60, 215, 1350, "OUTAGE CLOCK  ->  First successful agreed business transaction", 25, C.green, true);
edge("rto-clock", [[60,261],[1435,261]], "", "managed");
text("post-recovery", 1500, 215, 240, ["POST-RECOVERY", "Controlled failback"], 19, C.muted, true);
const recovery = [
  ["1  Detect / declare", "Incident operator", "Capture start and scope", "Probe symptoms + authority"],
  ["2  Authorize / fence", "Named decision owner", "Approve loss risk", "Stop competing writers"],
  ["3  Recover data", "Data / service operator", "Check seed or clean point", "Restore grants / secrets"],
  ["4  Restore execution", "Platform + EE / app", "Network, capacity, artifact", "Readiness before consumers"],
  ["5  Route / validate", "App + network operators", "DNS / client reconnect", "Business + message checks"],
  ["6  Reprotect / fail back", "Operators + IaC owner", "Check actual protection", "Reprotect; reconcile drift"],
];
recovery.forEach((p,i) => {
  const x=60+i*283;
  box(`recover-${i}`,x,315,262,215,p[0],p.slice(1),i===5?"delivery":"managed",{titleSize:23,size:20,pad:15});
  if(i<5) edge(`recover-edge-${i}`,[[x+262,422],[x+283,422]],"",i===4?"design":"managed");
});
edge("failback-loop", [[1606,530],[1606,602],[757,602],[757,555]], "Verify actual redundancy and backup health; re-seed, re-protect and reconcile approved IaC", "delivery", {source:"recover-5",target:"recover-2",label:{x:740,y:628,w:990,size:21}});
text("parallel-heading",60,699,1680,"PARALLEL PREREQUISITES   /   All must be usable from the recovery path",23,C.green,true);
const prereqs=[
  ["Control plane / network", "HCP / pipeline / DR runner", "Private DNS, egress and state", "Failed-region path unavailable"],
  ["Identity / secrets", "RBAC + certificates + keys", "Propagation and access proof"],
  ["Artifacts / capacity", "Images, code and quotas", "Available in target region"],
  ["Data / consumers", "Seed, lag or restore point", "Correct activation order"],
  ["Signals / health", "Readiness + transaction", "Not merely a healthy host"],
];
prereqs.forEach((p,i)=>box(`prereq-${i}`,60+i*340,752,320,160,p[0],p.slice(1),"neutral",{titleSize:23,size:19,pad:16}));
box("stable-endpoints",60,955,805,180,"Logical endpoint / resulting protection",[
  "Some configured services/listeners can retain a logical hostname.",
  "Verify SDK retry, DNS TTL, pools, identity and secondary readiness.",
  "Unplanned customer Storage failover -> LRS; re-enable geo.",
],"optional",{titleSize:27,size:23});
box("new-endpoints",905,955,835,180,"Restore or alternate regional host",[
  "A new database or app can require a different endpoint.",
  "Coordinate route/config changes with the sole approved writer.",
  "Recheck HA, backup/retention, grants and monitoring.",
],"design",{titleSize:27,size:23});
text("timing-warning",60,1170,1680,[
  "VMSS: 15s / 3 probes; default health grace 600s; separate repair grace PT30M. These are not an application RTO.",
  "After failover, re-protect or record a named owner, risk acceptance and deadline for the actual degraded posture.",
],23,C.ink,true);
footer("Sources: refined Word Section 6; resiliency/catalog.json; function/web/VMSS implementations. Service-specific endpoint behavior must be qualified.");

// 05: Separate cyber recovery from replication, and message data from metadata.
header("05", "data-message-protection", "Clean-data recovery and message continuity are different paths",
  "Replication can copy corruption. Durable processing also needs replay, ordering and duplicate-effect controls.", "4.2 P01-P03, 5.2-5.3, 6.0");
legend();
text("clean-title",60,270,800,"A. CLEAN-DATA RECOVERY",27,C.green,true);
text("message-title",950,270,790,"B. MESSAGE CONTINUITY",27,C.purple,true);
box("primary-data",60,335,340,125,"Primary data",["Valid writes or corruption"],"managed",{titleSize:27,size:22});
box("replicated-data",505,335,345,125,"Replicated copy",["May contain the same damage"],"optional",{titleSize:27,size:21});
edge("corruption",[[400,394],[505,394]],"", "gate",{source:"primary-data",target:"replicated-data"});
text("corruption-label",60,485,790,"A regional copy is not an independently protected clean point.",23,C.red,true);
box("catalog-controls",60,546,790,190,"Configured or selectable controls",[
  "SQL / PostgreSQL retention; Cosmos continuous backup",
  "Blob versioning + soft delete; optional eligible-blob PITR",
  "Vault purge protection; no blanket queue / table / file PITR",
],"managed",{titleSize:27,size:23});
rect("cyber-boundary",60,782,790,360,"design");
text("cyber-heading",84,803,740,"Separately approved cyber-recovery boundary",26,C.amber,true);
text("cyber-owner",84,844,730,"Security + data/backup owner; not provisioned by these patterns",21,C.amber);
const cleanSteps=[
  ["Protect", "Workload-supported isolated", "and immutable recovery points"],
  ["Restore", "Select a verified clean point", "Use isolated credentials / room"],
  ["Release", "Validate data and access", "Approve production activation"],
];
cleanSteps.forEach((p,i)=>{
  box(`clean-${i}`,84+i*252,900,232,175,p[0],p.slice(1),"neutral",{titleSize:25,size:18,pad:14});
  if(i<2)edge(`clean-edge-${i}`,[[316+i*252,978],[336+i*252,978]],"","design");
});
text("lock-note",84,1090,735,"Supported controls vary by workload; approve irreversible locks.",21,C.amber,true);
box("producer",950,335,235,140,"Producer",["Outbox / acknowledge"],"delivery",{titleSize:25,size:20});
box("bus",1235,335,235,125,"Service Bus",["Premium namespace"],"managed",{titleSize:25,size:20});
box("consumer",1520,335,220,125,"Consumer",["Idempotent effects"],"delivery",{titleSize:25,size:19});
edge("produce",[[1185,394],[1235,394]],"","delivery",{source:"producer",target:"bus"});
edge("consume",[[1470,394],[1520,394]],"","delivery",{source:"bus",target:"consumer"});
box("bus-gap",950,510,790,175,"Regional messaging choice - neither mode configured here",[
  "Data Geo-Replication copies messages and message state.",
  "Metadata Geo-DR does not copy message data.",
],"design",{titleSize:26,size:24});
const messageSteps=[
  ["1  Fence + inspect", "Stop conflicting producers/consumers; inspect readiness and lag"],
  ["2  Recover + reconnect", "Approved promotion/restore; verify credentials and client reconnect"],
  ["3  Replay + reconcile", "Inspect DLQ/backlog; preserve ordering; prevent duplicate effects"],
];
messageSteps.forEach((p,i)=>{
  box(`message-${i}`,950,735+i*125,790,105,p[0],[p[1]],"delivery",{titleSize:24,size:21,pad:13});
  if(i<2)edge(`message-edge-${i}`,[[1345,840+i*125],[1345,860+i*125]],"","delivery");
});
box("event-grid",950,1135,790,82,"Event Grid: separate dependency assessment, not an implemented 2.0 pattern.",[],"neutral",{titleSize:23,pad:18});
text("protection-warning",60,1180,790,["No RPO/RTO or isolated immutable-backup guarantee", "follows from enabling the current pattern controls."],23,C.ink,true);
footer("Sources: private-storage-account; SQL/PostgreSQL/Cosmos/Service Bus patterns; Microsoft Geo-Replication, immutable vault and Resource Guard guidance.");

// 06: No invented currency, multiplier or universal DR tier is shown.
header("06", "resiliency-cost-acceptance", "Choose the recovery design, then price and qualify it",
  "Proposed criticality profiles: example planning targets, not approved Compeer policy, guarantees or defaults.", "1.1, 4.2 F01-F03, 5.0.1, 7.0-7.2");
legend();
function duration(seconds) {
  if(seconds === 0)return "zero";
  return seconds < 3600 ? `<=${seconds/60} min` : `<=${seconds/3600} hour${seconds===3600?"":"s"}`;
}
const tierLabels = catalog.criticality_tiers.map((tier,i)=>[
  `T${i}  ${tier.label}`, `RTO ${duration(tier.illustrative_rto_seconds)} / RPO ${duration(tier.illustrative_rpo_seconds)}`,
  tier.mandatory_question_ids.length===13 ? "All 13 questions mandatory" : `${tier.mandatory_question_ids.length} mandatory; others conditional`,
]);
tierLabels.forEach((p,i)=>box(`tier-${i}`,60+i*425,280,405,170,p[0],p.slice(1),"optional",{titleSize:24,size:21,pad:17}));
text("tier-note",60,470,1680,"Business impact analysis approves actual targets. All 13 need a disposition; mandatory N/A needs approval, not compulsory replication.",22,C.ink,true);
box("baseline",60,535,520,150,"Regional baseline",[
  "Selected host, data, private network and telemetry", "Service-specific zonal and retention controls",
],"managed",{titleSize:27,size:21});
box("regional-dr",640,535,520,150,"Selected regional recovery",[
  "Secondary data/hosts, routing and capacity", "Most orchestration is not provisioned here",
],"design",{titleSize:27,size:21});
box("cyber-design",1220,535,520,150,"Independent cyber recovery",[
  "Isolated protection + clean-room restore", "Can augment either regional design",
],"design",{titleSize:27,size:21});
text("add-regional",594,585,42,"+",32,C.amber,true);
text("add-cyber",1174,585,42,"+",32,C.amber,true);
text("bom-title",60,723,1680,"BUILD A WORKLOAD BILL OF MATERIALS - NO UNIVERSAL 2x OR 2.5x MULTIPLIER",25,C.ink,true);
const terms=[
  ["Primary + secondary", "SKU, region, units, licenses"], ["Transfer + routing", "Replication, egress, DNS/edge"],
  ["Backup + telemetry", "Retention, ingestion, clean room"], ["Operations + drills", "Steady state + surge capacity"],
];
terms.forEach((p,i)=>box(`cost-${i}`,60+i*425,780,405,130,p[0],[p[1]],"neutral",{titleSize:25,size:20,pad:17}));
text("increment",60,950,805,"Incremental cost = design cost - baseline cost",27,C.green,true);
text("multiplier",905,950,835,"Multiplier = design cost / baseline cost (> 0)",27,C.green,true);
text("cost-scope",60,998,1680,"FinOps: use the same period, currency and discount basis; record dated rates, volumes and assumptions. No price quote is supplied.",22,C.muted);
text("accept-title",60,1057,1680,"ACCEPTANCE PATH   /   Actual service, region, quota and provider/API support must be checked",23,C.ink,true);
const owners=[
  ["Business", "Targets + failure scope"], ["Architecture", "Topology + dependency owners"],
  ["Security / data", "Isolation + retained clean points"], ["FinOps", "Priced baseline + DR design"],
  ["Operators + EE", "Measured failover + failback"],
];
owners.forEach((p,i)=>{
  box(`accept-${i}`,60+i*340,1110,320,115,p[0],[p[1]],"gate",{titleSize:24,size:19,pad:15});
  if(i<4)edge(`accept-edge-${i}`,[[380+i*340,1165],[400+i*340,1165]],"","gate");
});
footer("Sources: refined Word Sections 4.2 and 7; resiliency/catalog.json; actual pattern SKU constraints. Architecture choices require owner and cost approval.");

function svgFor(s) {
  const defs = [C.green,C.blue,C.amber,C.red,C.muted,C.purple,C.line].map(color =>
    `<marker id="arrow-${color.slice(1)}" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto" markerUnits="userSpaceOnUse"><path d="M0 0 L9 4.5 L0 9 Z" fill="${color}"/></marker>`).join("");
  const items=s.items.map(o=>{
    if(o.type==="rect") return `<rect id="${o.id}" x="${o.x}" y="${o.y}" width="${o.w}" height="${o.h}" rx="3" fill="${o.fill}" stroke="${o.stroke}" stroke-width="2"${o.dashed?' stroke-dasharray="9 6"':""}/>`;
    if(o.type==="edge") return `<polyline id="${o.id}" points="${o.points.map(p=>p.join(",")).join(" ")}" fill="none" stroke="${o.color}" stroke-width="2.5" marker-end="url(#arrow-${o.color.slice(1)})"${o.dashed?' stroke-dasharray="8 6"':""}/>`;
    const x=o.align==="right"?o.x+o.w:o.x;
    const bg=o.background?`<rect x="${o.x-4}" y="${o.y-2}" width="${o.w+8}" height="${o.h+4}" fill="${o.background}"/>`:"";
    return `${bg}<text id="${o.id}" x="${x}" y="${o.y+o.size}" font-family="Arial, Helvetica, sans-serif" font-size="${o.size}" font-weight="${o.bold?700:400}" fill="${o.color}" text-anchor="${o.align==="right"?"end":"start"}">${o.lines.map((line,i)=>`<tspan x="${x}" dy="${i?o.leading:0}">${xml(line)}</tspan>`).join("")}</text>`;
  }).join("\n");
  return `<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-labelledby="diagram-title diagram-desc"><title id="diagram-title">${xml(s.title)}</title><desc id="diagram-desc">Editable diagram ${s.number} of six. Refined Word sections ${xml(s.sections)}. Solid green indicates a configured boundary or capability, blue dashed a supported selection, amber dashed a separate design not provisioned, and red an evidence gate. See visual-sources/README.md for source evidence and limitations.</desc><defs>${defs}</defs>\n${items}\n</svg>\n`;
}

function drawioPage(s) {
  const cells=['<mxCell id="0"/>','<mxCell id="1" parent="0"/>'];
  for(const o of s.items) {
    if(o.id==="canvas")continue;
    if(o.type==="edge") {
      // Explicit waypoints preserve the published geometry; all connectors remain editable.
      const first=o.points[0], last=o.points.at(-1);
      const style=`edgeStyle=none;rounded=0;html=0;endArrow=block;endFill=1;strokeColor=${o.color};strokeWidth=2.5;dashed=${o.dashed?1:0};`;
      const mid=o.points.slice(1,-1).map(p=>`<mxPoint x="${p[0]}" y="${p[1]}"/>`).join("");
      cells.push(`<mxCell id="${o.id}" value="" style="${style}" edge="1" parent="1"><mxGeometry relative="1" as="geometry"><mxPoint x="${first[0]}" y="${first[1]}" as="sourcePoint"/><mxPoint x="${last[0]}" y="${last[1]}" as="targetPoint"/>${mid?`<Array as="points">${mid}</Array>`:""}</mxGeometry></mxCell>`);
    } else {
      let style,value="";
      let x=o.x,y=o.y;
      const parent=o.parent??"1";
      if(o.parent){const p=s.items.find(x=>x.id===o.parent);x-=p.x;y-=p.y;}
      if(o.type==="rect") style=`rounded=0;whiteSpace=wrap;html=0;fillColor=${o.fill};strokeColor=${o.stroke};strokeWidth=2;dashed=${o.dashed?1:0};container=1;collapsible=0;recursiveResize=0;`;
      else {
        value=xml(o.lines.join("\n")).replace(/\n/g,"&#xa;");
        style=`text;html=0;whiteSpace=wrap;overflow=hidden;align=${o.align??"left"};verticalAlign=top;spacing=0;fontFamily=Arial;fontSize=${o.size};fontColor=${o.color};fontStyle=${o.bold?1:0};lineHeight=1.32;strokeColor=none;fillColor=${o.background??"none"};`;
      }
      cells.push(`<mxCell id="${o.id}" value="${value}" style="${style}" vertex="1" parent="${parent}"><mxGeometry x="${x}" y="${y}" width="${o.w}" height="${o.h}" as="geometry"/></mxCell>`);
    }
  }
  return `<diagram id="${s.id}" name="${s.number} ${xml(s.title)}"><mxGraphModel dx="1800" dy="1360" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="0" page="1" pageScale="1" pageWidth="1800" pageHeight="1360" math="0" shadow="0"><root>${cells.join("\n")}</root></mxGraphModel></diagram>`;
}

const sourceFiles=[
  "Compeer-Module-2.0-Resiliency-Design-refined.docx", "composition-and-lifecycle.md", "ownership-and-composition.md", "resiliency/catalog.json",
  "implementations/function-stack/main.tf", "implementations/function-stack/composition.tf",
  "patterns/resource-services/main.tf", "patterns/resource-services/variables.tf", "patterns/resource-services/outputs.tf",
  "patterns/windows-function-app/main.tf", "modules/application-observability/main.tf",
  "modules/private-storage-account/main.tf", "patterns/cosmos-db/main.tf", "patterns/cosmos-db/variables.tf",
  "patterns/azure-sql/main.tf", "patterns/azure-sql/variables.tf", "patterns/postgresql/main.tf", "patterns/postgresql/variables.tf",
  "patterns/service-bus/main.tf", "patterns/service-bus/variables.tf",
  "patterns/vmss-application/main.tf", "patterns/vmss-application/variables.tf", "patterns/vmss-application/outputs.tf",
  "scripts/assess_resiliency.py", "scripts/test_assess_resiliency.py", "resiliency/README.md", "resiliency/review-corrections.md",
];
const sources=[];
for(const relative of sourceFiles) {
  const bytes=await fs.readFile(path.join(root,relative));
  sources.push({path:relative,sha256:createHash("sha256").update(bytes).digest("hex")});
}
if(catalog.patterns.length!==11 || catalog.patterns.some(p=>p.live_recovery_verified || p.rto_guarantee_seconds!==null || p.rpo_guarantee_seconds!==null)) {
  throw new Error("Catalogue qualification changed; review diagram claims before rebuilding.");
}
const expected=[
  ["patterns/cosmos-db/main.tf",["multiple_write_locations_enabled      = false","automatic_failover_enabled            = length(var.account.regions) > 1"]],
  ["modules/private-storage-account/main.tf",["isolated_immutable_backup       = false","live_restore_tested             = false"]],
  ["implementations/function-stack/main.tf",["application_insights = { enabled = false }","module.services.storage_accounts","module.services.identities"]],
  ["implementations/function-stack/composition.tf",["runtime_verified      = false","Function host roles have one writer"]],
];
for(const [relative,phrases]of expected){const source=await fs.readFile(path.join(root,relative),"utf8");for(const phrase of phrases)if(!source.includes(phrase))throw new Error(`Evidence changed: ${relative} / ${phrase}`);}
for(const s of drawings) {
  const ids=new Set();
  for(const o of s.items) {
    if(ids.has(o.id))layoutIssues.push(`${s.id}: duplicate element ${o.id}`);
    ids.add(o.id);
    if(o.parent) {
      const p=s.items.find(p=>p.id===o.parent);
      if(!p||o.x<p.x||o.y<p.y||o.x+o.w>p.x+p.w||o.y+o.h>p.y+p.h)layoutIssues.push(`${s.id}: child outside parent: ${o.id}`);
    }
  }
  const labels=s.items.filter(o=>o.type==="text").map(o=>{
    measure.font=`${o.bold?"bold ":""}${o.size}px Arial`;
    const width=Math.max(...o.lines.map(line=>measure.measureText(line).width));
    return {...o,w:width,x:o.align==="right"?o.x+o.w-width:o.x};
  });
  for(let i=0;i<labels.length;i++)for(let j=i+1;j<labels.length;j++) {
    const a=labels[i],b=labels[j];
    if(Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x)>2 && Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y)>2)layoutIssues.push(`${s.id}: text overlap ${a.id} / ${b.id}`);
  }
}
if(layoutIssues.length)throw new Error(`Layout checks failed:\n${layoutIssues.join("\n")}`);
for(const s of drawings) {
  const name=`Resiliency-${s.number}-${s.id}`;
  const svg=svgFor(s);
  await fs.writeFile(path.join(here,`${name}.svg`),svg);
  await sharp(Buffer.from(svg)).flatten({background:C.white}).resize(W*1.5,H*1.5).removeAlpha().png({compressionLevel:9,palette:true,colours:128,dither:0}).toFile(path.join(root,`${name}.png`));
}
await fs.writeFile(path.join(root,"Compeer-Module-2.0-Resiliency-Visuals.drawio"),
  `<?xml version="1.0" encoding="UTF-8"?>\n<mxfile host="app.diagrams.net" agent="Compeer diagram source" version="24.7.17" type="device" compressed="false">${drawings.map(drawioPage).join("\n")}</mxfile>\n`);
await fs.writeFile(path.join(here,"evidence.json"),JSON.stringify({
  schema_version:"1.0",reviewed_on:"2026-12-12",code_baseline:"99515d8c59528b4752a3ca1f6770a6806f10f284 plus enterprise review corrections; exact content hashes below",
  scope:"Visual explanation of configured module interfaces and proposed operating boundaries; not live recovery or owner acceptance proof.",
  document_changed:true,document_edit_scope:"Enterprise corrections, tiers, capability matrix, transaction RPO, reprotection and control-plane evidence; supplied format preserved.",source_files:sources,
  diagrams:drawings.map(s=>({number:s.number,title:s.title,word_sections:s.sections,png:`Resiliency-${s.number}-${s.id}.png`,svg:`visual-sources/Resiliency-${s.number}-${s.id}.svg`,elements:s.items.length})),
  external_sources:[
    {title:"HashiCorp module composition",url:"https://developer.hashicorp.com/terraform/language/modules/develop/composition"},
    {title:"Microsoft private endpoint subnet network policies",url:"https://learn.microsoft.com/en-us/azure/private-link/disable-private-endpoint-network-policy"},
    {title:"Microsoft Storage redundancy",url:"https://learn.microsoft.com/en-us/azure/storage/common/storage-redundancy"},
    {title:"Microsoft Service Bus Geo-Replication",url:"https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-geo-replication"},
    {title:"Microsoft immutable vault",url:"https://learn.microsoft.com/en-us/azure/backup/backup-azure-immutable-vault-concept"},
    {title:"Microsoft Resource Guard and multi-user authorization",url:"https://learn.microsoft.com/en-us/azure/backup/multi-user-authorization-concept"},
  ],
},null,2)+"\n");
console.log(JSON.stringify({diagrams:drawings.length,png_pixels:[W*1.5,H*1.5],sources:sources.length,output:root}));
