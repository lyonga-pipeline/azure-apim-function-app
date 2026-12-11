"""Optional application control plane; never owns the spoke or creates IAM grants."""

import json
import re
import uuid

from vending import ENVIRONMENTS, ROOT, digest, keys, names, require, text

PATTERNS = (
    "resource-services",
    "windows-function-app",
    "web-app",
    "azure-sql",
    "service-bus",
    "vmss-application",
    "aks",
    "container-apps",
    "api-management",
    "cosmos-db",
    "postgresql",
)
PREFIX = "application-infrastructure/"


def enabled(request):
    option = request.get("application_infrastructure", {"enabled": False})
    keys(
        option,
        ("enabled", "pattern", "environments", "release"),
        ("enabled",),
        "application infrastructure",
    )
    require(
        type(option["enabled"]) is bool,
        "Application infrastructure enabled must be boolean",
    )
    require(
        option["enabled"] or set(option) == {"enabled"},
        "Disabled app infrastructure must not contain deployment configuration",
    )
    return option["enabled"]


def contract(pattern, revision="base"):
    require(pattern in PATTERNS, "Select a supported 2.0 application pattern")
    require(
        revision in ("base", "application-insights-v1", "resiliency-v1"),
        "Unknown approved app input contract revision",
    )
    filename = (
        "variables.tf.snapshot"
        if revision == "base"
        else f"variables.{revision}.tf.snapshot"
    )
    path = ROOT / "contracts/application" / pattern / filename
    require(path.is_file(), "Self-contained 2.0 pattern contract is missing")
    content = path.read_text()
    return content, re.findall(r'^variable "([a-z_]+)"', content, re.MULTILINE)


def profile(request, config):
    approved = config.get("application_infrastructure", {}).get("patterns", {})
    pattern = request["application_infrastructure"]["pattern"]
    require(
        pattern in approved,
        "Selected 2.0 pattern has not been approved in platform configuration",
    )
    return approved[pattern]


def credentials(request, config, env):
    subscription = request["environments"][env]["subscription_id"]
    profiles = config["application_infrastructure"]["environments"][env][
        "subscriptions"
    ]
    require(
        subscription in profiles
        and request["appcode"] in profiles[subscription].get("applications", {}),
        "App subscription/application identity scope is not independently allowlisted",
    )
    return profiles[subscription]["applications"][request["appcode"]]


def naming(request, config):
    settings = config["application_infrastructure"]
    context = {field: request[field] for field in ("appcode", "app_name", "domain")}
    result = {"repository": settings["repository_name_template"].format(**context)}
    result["workspaces"] = {
        env: settings["workspace_name_template"].format(**context, environment=env)
        for env in ENVIRONMENTS
    }
    for value in (result["repository"], *result["workspaces"].values()):
        require(
            bool(re.fullmatch(r"[a-z0-9][a-z0-9-]{2,89}", value)),
            "Unsafe application infrastructure name",
        )
    require(
        len(set(result["workspaces"].values())) == 4,
        "App workspace names must include environment",
    )
    return result


def no_secrets(value):
    if isinstance(value, dict):
        for key, item in value.items():
            require(
                not re.search(
                    r"password|secret_value|client_secret|access_key|private_key|connection_string",
                    key,
                    re.I,
                ),
                "Keep secret values in protected workspace variables, not intake or Git",
            )
            no_secrets(item)
    elif isinstance(value, list):
        for item in value:
            no_secrets(item)


def validate(request, config):
    if not enabled(request):
        return
    option = request["application_infrastructure"]
    require(
        set(("pattern", "environments")) <= set(option),
        "App infrastructure needs a pattern and per-environment inputs",
    )
    _, inputs = contract(option["pattern"])
    approved = profile(request, config)
    settings = config["application_infrastructure"]
    require(
        approved["contract_verified"] is True,
        "Verify the published 2.0 pattern contract before enabling app infrastructure",
    )
    require(
        approved.get("dns_ownership_verified") is True,
        "Verify the published app pattern's DNS ownership against central policy; never create competing zone groups",
    )
    require(
        bool(
            re.fullmatch(
                r"app\.terraform\.io/Compeer-Financial-Services/[a-z0-9-]+/azurerm",
                approved["source"],
            )
        ),
        "Use an approved private-registry 2.0 pattern, not local/Git code",
    )
    require(
        approved["approved_versions"]
        and all(
            re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version)
            for version in approved["approved_versions"]
        ),
        "Approve exact stable 2.0 pattern versions",
    )
    if "release" in option:
        require(
            option["release"]
            in [
                {"source": approved["source"], "version": version}
                for version in approved["approved_versions"]
            ],
            "App pattern release differs from the approved pin",
        )
    require(
        isinstance(option["environments"], dict)
        and set(option["environments"]) == set(request["environments"]),
        "App environments must match selected foundation environments",
    )
    reviewers = settings["required_reviewer_group_ids"]
    require(
        len(set(reviewers)) >= 2,
        "Distinct platform/application reviewer groups are required",
    )
    for reviewer in reviewers:
        uuid.UUID(reviewer)
    net_ids, app_ids, app_sets = set(), set(), set()
    net_sets = set()
    # Reject sharing with any configured networking identity, not just this request.
    for env in ENVIRONMENTS:
        for auth in config["environments"][env]["subscriptions"].values():
            net_ids.update(
                str(uuid.UUID(auth[field]))
                for field in ("plan_client_id", "apply_client_id")
            )
            net_sets.update(auth.get("variable_set_ids", []))
    selected_net_ids = []
    for env, spec in request["environments"].items():
        net_auth = config["environments"][env]["subscriptions"][spec["subscription_id"]]
        selected_net_ids.extend(
            str(uuid.UUID(net_auth[field]))
            for field in ("plan_client_id", "apply_client_id")
        )
        item = option["environments"][env]
        keys(item, ("inputs",), (), "application environment")
        values = item.get("inputs", {})
        require(isinstance(values, dict), "App inputs must be an object")
        require(
            set(values) <= set(inputs) - {"owner", "location", "tags", "tenant_id"},
            "Unknown or platform-owned app input",
        )
        no_secrets(values)
        storage = values.get("storage_accounts", {})
        require(
            isinstance(storage, dict), "Application storage accounts must be an object"
        )
        pitr_requested = any(
            isinstance(item, dict)
            and item.get("blob_point_in_time_restore_days") is not None
            for item in storage.values()
        )
        if pitr_requested and "release" in option:
            require(
                approved.get("contract_revisions", {}).get(option["release"]["version"])
                == "resiliency-v1",
                "Blob PITR requires a published resiliency-capable release with its approved input contract revision",
            )
        monitoring = values.get("monitoring", {})
        require(
            isinstance(monitoring, dict), "Application monitoring must be an object"
        )
        expected_law = config["platforms"][env]["platform"][
            "log_analytics_workspace_id"
        ]
        if "log_analytics_workspace_id" in monitoring:
            require(
                isinstance(monitoring["log_analytics_workspace_id"], str)
                and monitoring["log_analytics_workspace_id"].lower()
                == expected_law.lower(),
                "Application monitoring must use the approved central LAW",
            )
        telemetry = monitoring.get("application_insights", {})
        require(
            isinstance(telemetry, dict),
            "Application Insights configuration must be an object",
        )
        require(
            "enabled" not in telemetry or type(telemetry["enabled"]) is bool,
            "Telemetry enablement must be boolean",
        )
        if telemetry.get("enabled", False):
            expected_naming = {
                "appcode": request["appcode"],
                "domain": request["domain"],
                "environment": env,
            }
            require(
                telemetry.get("naming", expected_naming) == expected_naming,
                "Telemetry naming is platform governed",
            )
            exception = telemetry.get("approved_security_exception")
            require(
                exception is None
                or exception
                == credentials(request, config, env).get(
                    "application_insights_security_exception"
                ),
                "Application callers cannot self-approve telemetry security exceptions",
            )
            for setting, permission in {
                "local_authentication_enabled": "allow_local_authentication",
                "internet_ingestion_enabled": "allow_public_ingestion",
                "internet_query_enabled": "allow_public_query",
            }.items():
                require(
                    setting not in telemetry or type(telemetry[setting]) is bool,
                    f"Telemetry {setting} must be boolean",
                )
                if telemetry.get(setting, False):
                    require(
                        isinstance(exception, dict)
                        and exception.get(permission) is True
                        and isinstance(exception.get("reference"), str)
                        and bool(exception["reference"].strip()),
                        f"Telemetry {setting} requires its specific approved security exception",
                    )
            selected_identities = telemetry.get("telemetry_identity_keys", [])
            require(
                isinstance(selected_identities, list)
                and all(isinstance(key, str) for key in selected_identities)
                and (
                    not selected_identities or option["pattern"] == "resource-services"
                ),
                "Telemetry identity selectors require resource-services; other hosts use their runtime identity or explicit publisher principal IDs",
            )
            for setting in (
                "private_link_ready",
                "entra_instrumentation_ready",
                "manage_telemetry_access",
                "manage_existing_telemetry_access",
            ):
                require(
                    setting not in telemetry or type(telemetry[setting]) is bool,
                    f"Telemetry {setting} must be boolean",
                )
            require(
                telemetry.get("local_authentication_enabled", False)
                or telemetry.get("entra_instrumentation_ready") is True,
                "Verify supported Entra instrumentation before requesting telemetry",
            )
            require(
                (
                    telemetry.get("internet_ingestion_enabled", False)
                    and telemetry.get("internet_query_enabled", False)
                )
                or telemetry.get("private_link_ready") is True,
                "Verify private telemetry connectivity before requesting private-only ingestion or querying",
            )
            require(
                not spec.get("services", {})
                .get("monitoring", {})
                .get("create_application_insights", False)
                or telemetry.get("mode", "create") == "existing",
                "Create Application Insights in only one state; reuse existing foundation telemetry",
            )
            if "release" in option:
                require(
                    approved.get("contract_revisions", {}).get(
                        option["release"]["version"], "base"
                    )
                    in ("application-insights-v1", "resiliency-v1"),
                    "Select a published telemetry-capable release with its approved input contract revision",
                )
                contract(
                    option["pattern"],
                    approved["contract_revisions"][option["release"]["version"]],
                )
        environment = settings["environments"][env]
        require(
            environment["agent_pool_id"].startswith("apool-"),
            "App infrastructure needs an approved private agent",
        )
        status = environment["hcp_status_check"]
        for field in ("name_template", "genre", "author_id"):
            text(status[field], f"App HCP status {field}")
        uuid.UUID(status["author_id"])
        require(
            "{workspace}" in status["name_template"],
            "App HCP status must identify its workspace",
        )
        auth = credentials(request, config, env)
        text(auth["hcp_team_id"], "Application HCP team")
        require(
            auth["hcp_team_id"].startswith("team-")
            and auth["hcp_team_id"] != config["hcp_platform_team_id"],
            "Use a distinct workspace-scoped application team",
        )
        for field in ("plan_client_id", "apply_client_id"):
            identity = str(uuid.UUID(auth[field]))
            require(
                identity not in net_ids and identity not in app_ids,
                "App identities must be distinct from networking, other environments and plan/apply phases",
            )
            app_ids.add(identity)
        variable_sets = auth.get("variable_set_ids", [])
        require(
            not (set(variable_sets) & (net_sets | app_sets)),
            "App credential variable sets cannot be shared with networking or other environments",
        )
        app_sets.update(variable_sets)
    require(
        len(selected_net_ids) == len(set(selected_net_ids)),
        "Networking identities must also remain environment- and phase-scoped when enabling app infrastructure",
    )
    configured_ids, configured_sets = [], []
    for environment in settings["environments"].values():
        for subscription in environment["subscriptions"].values():
            for auth in subscription["applications"].values():
                configured_sets.extend(auth.get("variable_set_ids", []))
                configured_ids.extend(
                    str(uuid.UUID(auth[field]))
                    for field in ("plan_client_id", "apply_client_id")
                )
    require(
        len(configured_ids) == len(set(configured_ids)),
        "App deployment identities cannot be shared between applications, subscriptions, environments or phases",
    )
    require(
        len(configured_sets) == len(set(configured_sets)),
        "App credential variable sets cannot be shared between applications or environments",
    )


def bootstrap(request, config):
    app_names = naming(request, config)
    settings = config["application_infrastructure"]
    envs = {}
    for env in ENVIRONMENTS:
        selected = env in request["environments"]
        environment = settings["environments"][env]
        auth = credentials(request, config, env) if selected else {}
        envs[env] = {
            "name": app_names["workspaces"][env],
            "selected": selected,
            "branch": "main",
            "agent_pool_id": environment["agent_pool_id"] if selected else None,
            "plan_client_id": auth.get("plan_client_id"),
            "apply_client_id": auth.get("apply_client_id"),
            "variable_set_ids": auth.get("variable_set_ids", []),
            "team_id": auth.get("hcp_team_id"),
        }
    return {
        "repository_name": app_names["repository"],
        "reviewed_seed": {
            "appcode": request["appcode"],
            "request_sha256": digest(request),
            "repository_kind": "application",
            "reviewer_group_ids": settings["required_reviewer_group_ids"],
            "status_checks": {
                env: {
                    **{
                        field: settings["environments"][env]["hcp_status_check"][field]
                        for field in ("genre", "author_id")
                    },
                    "name": settings["environments"][env]["hcp_status_check"][
                        "name_template"
                    ].format(workspace=app_names["workspaces"][env]),
                    "paths": [f"/environments/{env}/*"],
                }
                for env in request["environments"]
            },
        },
        "workspaces": {
            request["appcode"]: {
                "environment_settings": envs,
                "tags": {"owner": "application", "application": request["appcode"]},
            }
        },
    }


def handoff(request, config):
    app_names = naming(request, config)
    foundation = names(request, config)
    return {
        "grants_access": False,
        "project": foundation["project"],
        "repository": app_names["repository"],
        "release": request["application_infrastructure"]["release"],
        "environments": {
            env: {
                "workspace": app_names["workspaces"][env],
                "foundation_workspace": foundation["workspaces"][env],
                "subscription_id": spec["subscription_id"],
                "tenant_id": config["tenant_id"],
                "hcp_team_id": credentials(request, config, env)["hcp_team_id"],
                "federation": {
                    "issuer": "https://app.terraform.io",
                    "audience": "api://AzureADTokenExchange",
                    "phases": {
                        phase: {
                            "client_id": credentials(request, config, env)[
                                f"{phase}_client_id"
                            ],
                            "subject": f"organization:{config['hcp_organization']}:project:{foundation['project']}:workspace:{app_names['workspaces'][env]}:run_phase:{phase}",
                        }
                        for phase in ("plan", "apply")
                    },
                },
                "required_external_evidence": [
                    "Foundation apply and approved nonsecret output contract",
                    "App-only Azure write scopes; read/join only to approved network dependencies",
                    "No inherited project-wide app-team apply rights or global credentials",
                    "Separate production and plan/apply identities; no Owner default",
                    "Published 2.0 pattern and policy/DNS compatibility",
                    "Reviewed app plan, pilot apply and no-change second plan",
                ],
            }
            for env, spec in request["environments"].items()
        },
    }


def render(request, config):
    option = request["application_infrastructure"]
    require(
        "release" in option,
        "Resolve the approved app pattern release before generation",
    )
    revision = (
        profile(request, config)
        .get("contract_revisions", {})
        .get(option["release"]["version"], "base")
    )
    variables, inputs = contract(option["pattern"], revision)
    require(
        revision == "resiliency-v1"
        or not any(
            isinstance(item, dict)
            and item.get("blob_point_in_time_restore_days") is not None
            for env in option["environments"].values()
            for item in env.get("inputs", {}).get("storage_accounts", {}).values()
        ),
        "Blob PITR cannot be silently dropped by a legacy input contract",
    )
    app_names = naming(request, config)
    foundation = names(request, config)
    files = {
        "README.md": f"# {app_names['repository']}\n\nApplication infrastructure only; networking stays in {foundation['repository']}.\n\nEach selected environment consumes pinned 2.0 pattern {option['pattern']} {option['release']['version']} in its own state. Fill required nonsecret inputs and the approved foundation_contract after the foundation apply. Keep secrets in protected workspace variables. The foundation_ready gate starts false; change it only in a reviewed PR after IAM, DNS and dependency evidence is complete. No bootstrap action deploys Azure.\n",
        ".gitignore": ".terraform/\n*.tfstate*\n*.tfplan\ncrash.log\n*.auto.tfvars\n!terraform.tfvars.json\n",
        "platform-handoff.json": json.dumps(handoff(request, config), indent=2) + "\n",
        ".azuredevops/pull_request_template.md": "## Application Infrastructure Change\n\n- [ ] Approved pinned 2.0 pattern and correct environment\n- [ ] Foundation output contract and DNS ownership verified\n- [ ] Separate scoped deployment identities and workspace access\n- [ ] No networking resources redeclared or state adopted\n- [ ] Create/reuse ownership reviewed; no secrets in Git\n- [ ] Plan reviewed and production apply approved separately\n",
    }
    for env in ENVIRONMENTS:
        prefix = f"environments/{env}/"
        if env not in request["environments"]:
            files[prefix + "README.md"] = (
                "# Reserved Environment\n\nNo Terraform root, VCS binding, agent, team grant or credentials. Activate only through a reviewed lifecycle change.\n"
            )
            continue
        spec = request["environments"][env]
        values = {
            **option["environments"][env].get("inputs", {}),
            "location": spec["location"],
            "owner": app_names["workspaces"][env],
            "tags": {
                "application": request["appcode"],
                "environment": env,
                "owner": request["owner"],
            },
            "deployment_subscription_id": spec["subscription_id"],
            "deployment_tenant_id": config["tenant_id"],
            "foundation_ready": False,
        }
        if "tenant_id" in inputs:
            values["tenant_id"] = config["tenant_id"]
        monitoring = values.get("monitoring", {})
        if monitoring.get("application_insights", {}).get("enabled", False):
            require(
                revision in ("application-insights-v1", "resiliency-v1"),
                "App-owned telemetry requires an approved telemetry-capable pattern release",
            )
            monitoring = {
                **monitoring,
                "log_analytics_workspace_id": config["platforms"][env]["platform"][
                    "log_analytics_workspace_id"
                ],
            }
            monitoring["application_insights"] = {
                **monitoring["application_insights"],
                "naming": {
                    "appcode": request["appcode"],
                    "domain": request["domain"],
                    "environment": env,
                },
            }
            values["monitoring"] = monitoring
            values["tags"].update(
                {
                    "appcode": request["appcode"],
                    "source_repo": f"ado://{config['ado_organization']}/{config['ado_project']}/{app_names['repository']}",
                    "created_on": config["request_created_on"],
                    "criticality_tier": request["criticality_tier"],
                    "data_classification": request["data_classification"],
                    "lifecycle_state": "active",
                    "cost_center": request["cost_center"],
                    "gl_category": "cloud-infrastructure",
                    "dr_tier": request["dr_tier"],
                }
            )

        def emit(name, document):
            files[prefix + name + ".tf.json"] = json.dumps(document, indent=2) + "\n"

        emit(
            "main",
            {
                "module": {
                    "application": {
                        "source": option["release"]["source"],
                        "version": option["release"]["version"],
                        **{name: "${var." + name + "}" for name in inputs},
                        "depends_on": ["terraform_data.foundation_guard"],
                    }
                }
            },
        )
        files[prefix + "variables.tf"] = variables
        files[prefix + "terraform.tfvars.json"] = json.dumps(values, indent=2) + "\n"
        emit(
            "backend",
            {
                "terraform": {
                    "cloud": {
                        "organization": config["hcp_organization"],
                        "workspaces": {"name": app_names["workspaces"][env]},
                    }
                }
            },
        )
        emit(
            "versions",
            {
                "terraform": {
                    "required_version": "= 1.11.4",
                    "required_providers": {
                        "azurerm": {
                            "source": "hashicorp/azurerm",
                            "version": "= 4.81.0",
                        },
                        "azapi": {"source": "Azure/azapi", "version": "= 2.14.0"},
                    },
                },
                "provider": {
                    name: {
                        **({"features": {}} if name == "azurerm" else {}),
                        "subscription_id": "${var.deployment_subscription_id}",
                        "tenant_id": "${var.deployment_tenant_id}",
                        "use_cli": False,
                        "use_msi": False,
                        "use_oidc": "${var.tfc_azure_dynamic_credentials != null}",
                        "client_id_file_path": "${try(var.tfc_azure_dynamic_credentials.default.client_id_file_path, null)}",
                        "oidc_token_file_path": "${try(var.tfc_azure_dynamic_credentials.default.oidc_token_file_path, null)}",
                        **(
                            {"resource_provider_registrations": "none"}
                            if name == "azurerm"
                            else {"skip_provider_registration": True}
                        ),
                    }
                    for name in ("azurerm", "azapi")
                },
            },
        )
        rg_check = (
            "var.resource_group_id == var.foundation_contract.resource_group_id"
            if "resource_group_id" in inputs
            else 'var.resource_group_name == split("/", var.foundation_contract.resource_group_id)[4]'
        )
        condition = " && ".join(
            [
                "var.foundation_ready",
                "var.tfc_azure_dynamic_credentials != null",
                "var.deployment_subscription_id == "
                + json.dumps(spec["subscription_id"]),
                "var.deployment_tenant_id == " + json.dumps(config["tenant_id"]),
                "var.owner == " + json.dumps(app_names["workspaces"][env]),
                "var.foundation_contract.workspace == "
                + json.dumps(foundation["workspaces"][env]),
                'var.foundation_contract.contract_version == "0.1.0"',
                "startswith(lower(var.foundation_contract.resource_group_id), lower("
                + json.dumps(
                    f"/subscriptions/{spec['subscription_id']}/resourceGroups/"
                )
                + "))",
                'can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+$", var.foundation_contract.resource_group_id))',
                'trimspace(var.foundation_contract.evidence_reference) != ""',
                rg_check,
            ]
        )
        emit(
            "foundation",
            {
                "variable": {
                    "deployment_subscription_id": {"type": "string"},
                    "deployment_tenant_id": {"type": "string"},
                    "foundation_ready": {"type": "bool", "default": False},
                    "tfc_azure_dynamic_credentials": {
                        "type": "object({default=object({client_id_file_path=string,oidc_token_file_path=string}),aliases=map(object({client_id_file_path=string,oidc_token_file_path=string}))})",
                        "default": None,
                        "sensitive": True,
                    },
                    "foundation_contract": {
                        "type": "object({workspace=string, contract_version=string, resource_group_id=string, evidence_reference=string})",
                        "default": None,
                    },
                },
                "resource": {
                    "terraform_data": {
                        "foundation_guard": {
                            "lifecycle": {
                                "precondition": [
                                    {
                                        "condition": "${try(" + condition + ", false)}",
                                        "error_message": "Application apply requires the matching approved foundation output contract and scoped IAM/DNS evidence; do not adopt or recreate networking resources.",
                                    }
                                ]
                            }
                        }
                    }
                },
            },
        )
        emit(
            "outputs",
            {
                "output": {
                    "deployment_context": {
                        "value": {
                            "workspace": app_names["workspaces"][env],
                            "environment": env,
                            "pattern": option["pattern"],
                        }
                    }
                }
            },
        )
    return files
