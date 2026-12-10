"""Validated, deterministic spoke requests. Azure resources belong only to the blueprint."""

import argparse
import datetime as dt
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import re
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]
ENVIRONMENTS = ("dev", "test", "uat", "prod")
BOOTSTRAP_WORKSPACE = "compeer-spoke-self-service-bootstrap"
BOOTSTRAP_ORGANIZATION = "Compeer-Financial-Services"
RFC1918 = tuple(
    ipaddress.ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def parse_json(content):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"Duplicate JSON key: {key}")
            result[key] = value
        return result

    return json.loads(content, object_pairs_hook=unique)


def read(path):
    path = Path(path)
    require(
        not path.is_symlink(), "JSON configuration and ledger files cannot be symlinks"
    )
    return parse_json(path.read_text())


def digest(value):
    return hashlib.sha256(
        json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()


def bootstrap_scope(config):
    require(
        config["bootstrap_workspace"] == BOOTSTRAP_WORKSPACE,
        "Use only the dedicated self-service bootstrap workspace; never the other team's state",
    )
    require(
        config["hcp_organization"] == BOOTSTRAP_ORGANIZATION,
        "Bootstrap organization must match the dedicated cloud block",
    )
    return {"organization": BOOTSTRAP_ORGANIZATION, "workspace": BOOTSTRAP_WORKSPACE}


def keys(value, allowed, required, label):
    require(isinstance(value, dict), f"{label} must be an object")
    require(
        not (set(value) - set(allowed)),
        f"Unknown {label} fields: {set(value) - set(allowed)}",
    )
    require(
        set(required) <= set(value),
        f"Missing {label} fields: {set(required) - set(value)}",
    )


def text(value, label):
    require(
        isinstance(value, str) and value.strip() == value and bool(value),
        f"{label} requires nonempty text",
    )
    require(
        not any(x in value.lower() for x in ("replace_", "<", ">")),
        f"{label} still contains a placeholder",
    )
    return value


def network(cidr):
    net = ipaddress.ip_network(cidr, strict=True)
    require(
        net.version == 4 and any(net.subnet_of(p) for p in RFC1918),
        f"Use canonical RFC1918 IPv4 CIDR: {cidr}",
    )
    return net


def no_overlap(items, label):
    for i, (left_name, left) in enumerate(items):
        for right_name, right in items[i + 1 :]:
            require(
                not left.overlaps(right),
                f"{label}: {left_name} {left} overlaps {right_name} {right}",
            )


def validate(request, config, inventory, others=(), now=None):
    bootstrap_scope(config)
    uuid.UUID(config["intake_repository_id"])
    keys(
        request,
        (
            "schema_version",
            "appcode",
            "app_name",
            "application",
            "owner",
            "cost_center",
            "domain",
            "criticality_tier",
            "data_classification",
            "dr_tier",
            "environments",
            "release",
            "application_infrastructure",
        ),
        (
            "schema_version",
            "appcode",
            "app_name",
            "application",
            "owner",
            "cost_center",
            "domain",
            "criticality_tier",
            "data_classification",
            "dr_tier",
            "environments",
        ),
        "request",
    )
    require(
        type(request["schema_version"]) is int and request["schema_version"] == 1,
        "Unsupported request schema",
    )
    require(
        bool(re.fullmatch(r"[a-z][a-z0-9]{2,11}", request["appcode"])),
        "appcode: 3-12 lowercase letters/digits, starting with a letter",
    )
    require(
        bool(re.fullmatch(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*", request["app_name"]))
        and 3 <= len(request["app_name"]) <= 40,
        "app_name: 3-40 lowercase letters/digits with single hyphen separators",
    )
    for field in (
        "application",
        "owner",
        "cost_center",
        "domain",
        "criticality_tier",
        "data_classification",
        "dr_tier",
    ):
        text(request[field], field)
    require(request["domain"] in config["approved_domains"], "Domain is not approved")
    require(
        config["blueprint_source"].startswith("app.terraform.io/"),
        "Use the published private HCP blueprint, not a local/Git fallback",
    )
    require(
        len(config["blueprint_source"].split("/")) == 4,
        "Invalid registry module source",
    )
    require(
        config["naming_approved"] is True,
        "Platform must confirm naming templates before provisioning",
    )
    require(
        config["blueprint_contract_verified"] is True,
        "Validate the published blueprint interface against this catalogue before enabling vending",
    )
    require(
        len(set(config["required_reviewer_group_ids"])) >= 2,
        "Platform and network reviewer groups are required",
    )
    for group in config["required_reviewer_group_ids"]:
        uuid.UUID(group)
    uuid.UUID(config["tenant_id"])
    uuid.UUID(config["ado_project_id"])
    require(
        config["hcp_platform_team_id"].startswith("team-"),
        "Configure the platform HCP team",
    )
    require(
        isinstance(request["environments"], dict) and request["environments"],
        "Select at least one environment",
    )
    require(
        set(request["environments"]) <= set(ENVIRONMENTS),
        "Only dev/test/uat/prod are supported",
    )
    current = now or dt.datetime.now(dt.timezone.utc)
    observed = dt.datetime.fromisoformat(
        inventory["observed_at"].replace("Z", "+00:00")
    )
    require(observed.tzinfo is not None, "Inventory timestamp needs timezone")
    age = (current - observed).total_seconds()
    require(
        0 <= age <= config["inventory_max_age_hours"] * 3600,
        "IPAM snapshot is stale or future-dated; refresh before approval/apply",
    )
    require(
        inventory["complete"] is True,
        "IPAM must attest complete hub/on-prem/other-spoke inventory",
    )
    reserved = [
        (item["owner"], network(item["cidr"])) for item in inventory["reserved_ranges"]
    ]
    allocations = inventory["allocations"]
    for allocation in allocations:
        if (
            allocation["appcode"] != request["appcode"]
            or allocation["environment"] not in request["environments"]
        ):
            reserved.extend(
                (
                    f'IPAM {allocation["appcode"]}/{allocation["environment"]}',
                    network(c),
                )
                for c in allocation["address_space"]
            )
    own = []
    for other in others:
        require(
            other["appcode"] != request["appcode"],
            "Application already vended; use its existing repo/state",
        )
        for env, spec in other["environments"].items():
            reserved.extend(
                (f'{other["appcode"]}/{env}', network(c)) for c in spec["address_space"]
            )
    for env, spec in request["environments"].items():
        keys(
            spec,
            (
                "subscription_id",
                "location",
                "address_space",
                "subnet_count",
                "subnets",
                "private_endpoint_subnet_key",
                "ipam_reference",
                "services",
            ),
            (
                "subscription_id",
                "location",
                "address_space",
                "subnet_count",
                "subnets",
                "private_endpoint_subnet_key",
                "ipam_reference",
            ),
            env,
        )
        uuid.UUID(spec["subscription_id"])
        profile = config["environments"][env]
        require(
            spec["subscription_id"] in profile["subscriptions"],
            f"{env}: subscription not allowlisted",
        )
        credentials = profile["subscriptions"][spec["subscription_id"]]
        for field in ("plan_client_id", "apply_client_id"):
            uuid.UUID(credentials[field])
        require(
            profile["agent_pool_id"].startswith("apool-"),
            "Use the approved private HCP agent pool",
        )
        status = profile.get("hcp_status_check", {})
        for field in ("name_template", "genre", "author_id"):
            text(status.get(field), f"{env} HCP status {field}")
        uuid.UUID(status["author_id"])
        require(
            "{workspace}" in status["name_template"],
            "HCP status name must identify its exact workspace",
        )
        require(
            spec["location"] in config["approved_locations"], "Region is not approved"
        )
        text(spec["ipam_reference"], "ipam_reference")
        require(
            isinstance(spec["address_space"], list) and spec["address_space"],
            "Supply VNet CIDRs",
        )
        nets = [network(c) for c in spec["address_space"]]
        require(
            all(n.prefixlen <= 29 for n in nets), "VNet prefixes must be /29 or larger"
        )
        own.extend((env, n) for n in nets)
        for n in nets:
            for owner, reserved_net in reserved:
                require(
                    not n.overlaps(reserved_net),
                    f"{env}: {n} overlaps reserved {owner} {reserved_net}",
                )
        subnets = spec["subnets"]
        require(
            isinstance(subnets, dict) and 2 <= len(subnets) <= 64,
            "Provide 2-64 named subnets including private endpoints",
        )
        require(
            type(spec["subnet_count"]) is int and spec["subnet_count"] == len(subnets),
            "subnet_count must equal supplied subnet map size",
        )
        normalized = [key.lower().replace("_", "-") for key in subnets]
        require(
            len(set(normalized)) == len(subnets),
            "Subnet names collide after naming normalization",
        )
        ranges = []
        for name, subnet in subnets.items():
            require(
                bool(re.fullmatch(r"[a-zA-Z0-9]+(?:[-_][a-zA-Z0-9]+)*", name)),
                "Invalid logical subnet name",
            )
            keys(
                subnet,
                (
                    "address_prefixes",
                    "service_endpoints",
                    "delegations",
                    "rules",
                    "routes",
                    "bgp_route_propagation_enabled",
                ),
                ("address_prefixes",),
                f"subnet {name}",
            )
            require(
                subnet.get("bgp_route_propagation_enabled", False) is False,
                "Spoke baseline disables BGP propagation",
            )
            require(
                isinstance(subnet["address_prefixes"], list)
                and len(subnet["address_prefixes"]) == 1,
                "This intake supports one IPv4 prefix per subnet",
            )
            for cidr in subnet["address_prefixes"]:
                subnet_net = network(cidr)
                require(
                    subnet_net.prefixlen <= 29, "Azure subnets must be /29 or larger"
                )
                require(
                    any(subnet_net.subnet_of(n) for n in nets),
                    f"{name}: subnet is outside VNet",
                )
                ranges.append((name, subnet_net))
            for delegation in subnet.get("delegations", {}).values():
                keys(delegation, ("name", "actions"), ("name",), "delegation")
                require(
                    delegation["name"] in config["approved_delegations"],
                    "Subnet delegation is not approved",
                )
                if delegation["name"] == "Microsoft.Web/serverFarms":
                    require(
                        ranges[-1][1].prefixlen <= 26,
                        "Web integration baseline requires /26 or larger",
                    )
            # Route/NSG changes remain exceptional: baseline routing comes from the blueprint.
            require(
                not subnet.get("routes"),
                "Custom routes require a separate reviewed network change",
            )
            require(
                not subnet.get("rules"),
                "Initial vending uses baseline NSGs; add explicit application rules in a reviewed follow-up PR",
            )
        no_overlap(ranges, f"{env} subnet overlap")
        pe = spec["private_endpoint_subnet_key"]
        require(pe in subnets, "Private endpoint subnet key does not exist")
        require(
            not subnets[pe].get("delegations")
            and not subnets[pe].get("service_endpoints"),
            "Endpoint subnet must not be delegated or use service endpoints",
        )
        platform = config["platforms"][env]
        require(
            platform["platform"]["management_contract_version"] == "0.1.0"
            and platform["platform"]["connectivity_contract_version"] == "0.1.0",
            "Blueprint requires management/connectivity 0.1.0 contracts",
        )
        for hub in platform["platform"]["hub_address_space"]:
            for n in nets:
                require(not n.overlaps(network(hub)), "VNet overlaps hub")
        require(
            platform["private_endpoint_dns_mode"] in ("policy", "terraform"),
            "Select DNS owner",
        )
        require(
            platform["private_endpoint_dns_mode"] != "policy"
            or platform["policy_dns_registration_approved"] is True,
            "Policy DNS rollout approval required",
        )
        require(
            bool(platform["platform"]["dns_server_ips"]),
            "Approved resolver IPs required",
        )
        services = spec.get("services", {})
        keys(
            services,
            (
                "key_vault",
                "storage_accounts",
                "monitoring",
                "operations",
                "workload_access_group_ids",
            ),
            (),
            "services",
        )
        require(
            services.get("key_vault", {}).get("enabled", True) is True,
            "Vended foundation retains its dedicated vault",
        )
        service_fields = {
            "key_vault": (
                "enabled",
                "name",
                "sku_name",
                "secret_readers",
                "secret_officer_group_ids",
            ),
            "monitoring": (
                "enabled",
                "create_application_insights",
                "existing_application_insights",
                "manage_existing_telemetry_access",
                "alerts_enabled",
                "create_failed_requests_alert",
                "existing_failed_requests_alert",
                "sampling_percentage",
                "failed_request_threshold",
                "internet_ingestion_enabled",
                "internet_query_enabled",
                "private_link_ready",
            ),
            "operations": (
                "create_action_group",
                "platform_action_group_keys",
                "notification_emails",
                "action_group_ids",
            ),
        }
        for service, allowed in service_fields.items():
            keys(services.get(service, {}), allowed, (), service)
        vault = services.get("key_vault", {})
        for reader in vault.get("secret_readers", {}).values():
            keys(
                reader,
                ("principal_id", "principal_type"),
                ("principal_id",),
                "vault reader",
            )
            uuid.UUID(reader["principal_id"])
        for principal in vault.get("secret_officer_group_ids", {}).values():
            uuid.UUID(principal)
        monitoring = services.get("monitoring", {})
        for field, allowed in {
            "existing_application_insights": ("id", "workspace_id"),
            "existing_failed_requests_alert": (
                "id",
                "application_insights_id",
                "action_group_ids",
            ),
        }.items():
            if monitoring.get(field) is not None:
                keys(monitoring[field], allowed, allowed, field)
        for grant in services.get("workload_access_group_ids", {}).values():
            keys(
                grant,
                ("principal_id", "role", "resource_group_keys"),
                ("principal_id", "role"),
                "access grant",
            )
            uuid.UUID(grant["principal_id"])
            require(
                grant["role"] in ("Reader", "Contributor"),
                "No privileged roles in app access grants",
            )
        for account in services.get("storage_accounts", {}).values():
            keys(
                account,
                (
                    "enabled",
                    "name",
                    "replication_type",
                    "delete_retention_days",
                    "grant_workload_blob_access",
                ),
                (),
                "storage account",
            )
            require(
                account.get("enabled", True) is True,
                "Omit unneeded storage rather than submitting disabled resources",
            )
    no_overlap(own, "VNet/environment overlap")
    for env, spec in request["environments"].items():
        matching = [
            a
            for a in allocations
            if a["appcode"] == request["appcode"] and a["environment"] == env
        ]
        require(
            len(matching) == 1
            and matching[0]["reference"] == spec["ipam_reference"]
            and sorted(matching[0]["address_space"]) == sorted(spec["address_space"]),
            f"{env}: IPAM must confirm this exact allocation, owner and reference",
        )
    if "release" in request:
        release = request["release"]
        keys(release, ("source", "version"), ("source", "version"), "release")
        require(
            release["source"] == config["blueprint_source"],
            "Blueprint source differs from approved source",
        )
        require(
            release["version"] in config["approved_blueprint_versions"],
            "Release not approved",
        )
        require(
            bool(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", release["version"])),
            "Pin a stable exact blueprint version",
        )
    from app_infra import validate as validate_application

    validate_application(request, config)
    return request


def latest_approved(config, available):
    versions = set(available) & set(config["approved_blueprint_versions"])
    versions = [v for v in versions if re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", v)]
    require(bool(versions), "No published stable approved blueprint release available")
    return max(versions, key=lambda v: tuple(map(int, v.split("."))))


def names(request, config):
    context = {
        "appcode": request["appcode"],
        "app_name": request["app_name"],
        "domain": request["domain"],
    }
    result = {
        "repository": config["repository_name_template"].format(**context),
        "project": config["project_name_template"].format(**context),
    }
    result["workspaces"] = {
        env: config["workspace_name_template"].format(**context, environment=env)
        for env in ENVIRONMENTS
    }
    for value in [
        result["repository"],
        result["project"],
        *result["workspaces"].values(),
    ]:
        require(
            bool(re.fullmatch(r"[a-z0-9][a-z0-9-]{2,89}", value)),
            "Generated name violates approved safe naming format",
        )
    require(
        len(set(result["workspaces"].values())) == 4,
        "Workspace naming must include environment",
    )
    from app_infra import enabled, naming

    if enabled(request):
        result["application_infrastructure"] = naming(request, config)
        app = result["application_infrastructure"]
        require(
            app["repository"] != result["repository"],
            "Application and networking repositories must be distinct",
        )
        require(
            not (set(app["workspaces"].values()) & set(result["workspaces"].values())),
            "Application and networking workspace names must be distinct",
        )
    return result


def handoff(request, config):
    naming = names(request, config)
    result = {
        "schema_version": 1,
        "appcode": request["appcode"],
        "request_sha256": digest(request),
        "grants_access": False,
        "environments": {
            env: {
                "subscription_id": spec["subscription_id"],
                "tenant_id": config["tenant_id"],
                "ipam_reference": spec["ipam_reference"],
                "address_space": spec["address_space"],
                "subnets": spec["subnets"],
                "workspace": naming["workspaces"][env],
                "federation": {
                    "issuer": "https://app.terraform.io",
                    "audience": "api://AzureADTokenExchange",
                    "phases": {
                        phase: {
                            "client_id": config["environments"][env]["subscriptions"][
                                spec["subscription_id"]
                            ][f"{phase}_client_id"],
                            "subject": f'organization:{config["hcp_organization"]}:project:{naming["project"]}:workspace:{naming["workspaces"][env]}:run_phase:{phase}',
                        }
                        for phase in ("plan", "apply")
                    },
                },
                "platform": config["platforms"][env],
                "required_external_evidence": [
                    "scoped IAM and federation",
                    "DNS policy and private resolution",
                    "central attachment_contract consumption",
                    "symmetric routing and NSG reachability",
                    "diagnostic delivery",
                    "successful pilot apply and no-change second plan",
                ],
            }
            for env, spec in request["environments"].items()
        },
    }
    from app_infra import enabled, handoff as application_handoff

    if enabled(request):
        result["application_infrastructure"] = application_handoff(request, config)
    return result


def render(request, config):
    require(
        "release" in request,
        "Resolve and pin the registry release before generating a PR",
    )
    naming = names(request, config)
    contract = ROOT / "contracts/blueprint-variables.tf.snapshot"
    require(
        contract.is_file(), "The self-contained blueprint contract snapshot is missing"
    )
    variables = contract.read_text()
    inputs = re.findall(r'^variable "([a-z_]+)"', variables, re.MULTILINE)
    # Stable creation date is reviewed in the request PR, not recalculated on each run.
    files = {
        "platform-handoff.json": json.dumps(handoff(request, config), indent=2) + "\n",
        "README.md": f'# {naming["repository"]}\n\nPlatform-owned spoke foundations only. App runtime belongs in its application repository.\n\nSelected environments: {", ".join(request["environments"])}. Four HCP workspaces are reserved; unselected workspaces have no VCS binding or Azure credentials.\n\nEach environment independently pins blueprint {request["release"]["version"]}. Approve plans before applying. Central peering/routing is a separate platform-owned workflow consuming attachment_contract; creation does not prove connectivity.\n',
        ".gitignore": ".terraform/\n*.tfstate*\n*.tfplan\ncrash.log\n*.auto.tfvars\n!terraform.tfvars.json\n",
        ".azuredevops/pull_request_template.md": "## Foundation Change\n\n- [ ] Correct environment and existing workspace\n- [ ] IPAM and subnet capacity reviewed\n- [ ] Network/platform approval recorded\n- [ ] Plan reviewed: no unintended delete/replacement\n- [ ] DNS, NSG and attachment impact reviewed\n- [ ] No secrets in code or plan attachments\n- [ ] Production apply approved separately\n",
    }
    for env in ENVIRONMENTS:
        prefix = f"environments/{env}/"
        if env not in request["environments"]:
            files[prefix + "README.md"] = (
                "# Reserved Environment\n\nNot selected. No Terraform root, VCS binding or credentials. Enable through the platform-owned onboarding change process, never retarget another environment's state.\n"
            )
            continue
        spec = request["environments"][env]
        platform = config["platforms"][env]
        values = {
            "subscription_id": spec["subscription_id"],
            "tenant_id": config["tenant_id"],
            "location": spec["location"],
            "environment": env,
            "appcode": request["appcode"],
            "domain": request["domain"],
            "address_space": spec["address_space"],
            "subnets": spec["subnets"],
            "private_endpoint_subnet_key": spec["private_endpoint_subnet_key"],
            "gateway_transit_enabled": True,
            "manage_hub_attachment": False,
            "inspection_address_prefixes": [],
            "platform": platform["platform"],
            "egress_next_hop_ip": platform["egress_next_hop_ip"],
            "private_endpoint_dns_mode": platform["private_endpoint_dns_mode"],
            "policy_dns_registration_approved": platform[
                "policy_dns_registration_approved"
            ],
            "reserved_address_spaces": platform.get("reserved_address_spaces", []),
            "workload_tags": {
                "application": request["application"],
                "owner": request["owner"],
                "source_repo": f'ado://{config["ado_organization"]}/{config["ado_project"]}/{naming["repository"]}',
                "created_on": config["request_created_on"],
                "criticality_tier": request["criticality_tier"],
                "data_classification": request["data_classification"],
                "lifecycle_state": "active",
                "cost_center": request["cost_center"],
                "gl_category": "cloud-infrastructure",
                "dr_tier": request["dr_tier"],
            },
        }
        values.update(spec.get("services", {}))
        assignments = {
            "source": json.dumps(request["release"]["source"]),
            "version": json.dumps(request["release"]["version"]),
            **{name: f"var.{name}" for name in inputs},
        }
        width = max(map(len, assignments))
        files[prefix + "main.tf"] = (
            'module "blueprint" {\n'
            + "".join(
                f"  {name:<{width}} = {value}\n" for name, value in assignments.items()
            )
            + "}\n"
        )
        files[prefix + "variables.tf"] = variables
        files[prefix + "terraform.tfvars.json"] = json.dumps(values, indent=2) + "\n"
        files[prefix + "backend.tf"] = (
            "terraform {\n  cloud {\n    organization = "
            + json.dumps(config["hcp_organization"])
            + "\n    workspaces { name = "
            + json.dumps(naming["workspaces"][env])
            + " }\n  }\n}\n"
        )
        files[prefix + "versions.tf"] = (
            'terraform {\n  required_version = "= 1.11.4"\n  required_providers {\n    azurerm = {\n      source  = "hashicorp/azurerm"\n      version = "= 4.81.0"\n    }\n  }\n}\nprovider "azurerm" {\n  features {}\n  subscription_id = var.subscription_id\n  tenant_id       = var.tenant_id\n  use_oidc        = true\n}\n'
        )
        output_names = (
            "contract_version",
            "context",
            "resource_group_ids",
            "resource_group_names",
            "subnet_ids",
            "spoke_virtual_network_id",
            "attachment_contract",
            "workload_identity",
            "key_vault",
            "application_services",
            "log_analytics_workspace_id",
        )
        files[prefix + "outputs.tf"] = "".join(
            f'output "{name}" {{\n  value = module.blueprint.{name}\n}}\n'
            for name in output_names
        )
    from app_infra import PREFIX, enabled, render as render_application

    if enabled(request):
        files.update(
            {
                PREFIX + path: content
                for path, content in render_application(request, config).items()
            }
        )
    return files


def bootstrap_application(request, config):
    naming = names(request, config)
    envs = {}
    for env in ENVIRONMENTS:
        selected = env in request["environments"]
        spec = request["environments"].get(env)
        profile = config["environments"][env]
        auth = profile["subscriptions"][spec["subscription_id"]] if selected else {}
        envs[env] = {
            "name": naming["workspaces"][env],
            "selected": selected,
            "variable_set_ids": auth.get("variable_set_ids", []),
            "plan_client_id": auth.get("plan_client_id"),
            "apply_client_id": auth.get("apply_client_id"),
            "agent_pool_id": profile["agent_pool_id"] if selected else None,
            "branch": "main",
        }
    result = {
        "organization_name": config["hcp_organization"],
        "ado_organization": config["ado_organization"],
        "project_id": config["ado_project_id"],
        "project_name": config["ado_project"],
        "repository_name": naming["repository"],
        "branch_name": "main",
        "pipeline_name": "Terraform-Repo-Seed",
        "yml_path": "IAC-Build-Validation.yml",
        "description": request["application"] + " spoke foundation",
        "workspace_profile": "spoke",
        "project_variable_sets": [],
        "platform_team_id": config["hcp_platform_team_id"],
        "reviewed_seed": {
            "appcode": request["appcode"],
            "request_sha256": digest(request),
            "reviewer_group_ids": config["required_reviewer_group_ids"],
            "status_checks": {
                env: {
                    "name": config["environments"][env]["hcp_status_check"][
                        "name_template"
                    ].format(workspace=naming["workspaces"][env]),
                    "genre": config["environments"][env]["hcp_status_check"]["genre"],
                    "author_id": config["environments"][env]["hcp_status_check"][
                        "author_id"
                    ],
                    "paths": [f"/environments/{env}/*"],
                }
                for env in request["environments"]
            },
        },
        "tags": {"owner": "platform", "application": request["appcode"]},
        "workspaces": {
            request["appcode"]: {
                "environment_settings": envs,
                "tags": {"owner": "platform", "application": request["appcode"]},
            }
        },
    }
    from app_infra import bootstrap, enabled

    if enabled(request):
        result["application_infrastructure"] = bootstrap(request, config)
    return result


def build_all(root, config, inventory):
    paths = sorted((root / "requests").glob("*.json"))
    requests = [read(path) for path in paths]
    require(
        len({r["appcode"] for r in requests}) == len(requests),
        "Duplicate application requests",
    )
    for i, request in enumerate(requests):
        require(
            paths[i].stem == request["appcode"], "Request filename must match appcode"
        )
        validate(request, config, inventory, requests[:i] + requests[i + 1 :])
    result = {}
    generated = [names(request, config) for request in requests]
    for field in ("repository", "project"):
        entries = [entry[field] for entry in generated]
        if field == "repository":
            entries += [
                entry["application_infrastructure"][field]
                for entry in generated
                if "application_infrastructure" in entry
            ]
        require(
            len(set(entries)) == len(entries),
            f"Naming template produces duplicate {field} names",
        )
    workspace_names = [
        name for entry in generated for name in entry["workspaces"].values()
    ]
    workspace_names += [
        name
        for entry in generated
        if "application_infrastructure" in entry
        for name in entry["application_infrastructure"]["workspaces"].values()
    ]
    require(
        len(set(workspace_names)) == len(workspace_names),
        "Duplicate workspace names across applications",
    )
    for request in requests:
        result[request["appcode"]] = bootstrap_application(request, config)
    return {
        "organization": config["hcp_organization"],
        "platform_team_id": config["hcp_platform_team_id"],
        "applications": result,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("validate", "bootstrap-inputs"))
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    config = read(args.root / "config/platform.json")
    inventory = read(args.root / "config/ipam.json")
    result = build_all(args.root, config, inventory)
    if args.command == "bootstrap-inputs":
        require(args.output is not None, "--output required")
        args.output.write_text(json.dumps(result, indent=2) + "\n")
    count = sum(
        8 if "application_infrastructure" in application else 4
        for application in result["applications"].values()
    )
    print(
        f'Validated {len(result["applications"])} applications; {count} isolated workspaces'
    )


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError) as exc:
        sys.exit(str(exc))
