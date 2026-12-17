"""Prepare the JCR repository descriptor for a fresh, isolated lab."""
import copy
import json
import sys

config = json.load(sys.stdin)
print("Sections", list(config), file=sys.stderr)


def group(kind):
    return config.setdefault(kind + "RepoConfigs", [])


def template(kind):
    items = group(kind)
    for item in items:
        if item["packageType"].lower() == "docker":
            print("Docker template", item["key"], {k: list(v) for k, v in item.items()
                                                  if isinstance(v, dict)}, file=sys.stderr)
            return copy.deepcopy(item)
    return {
        "type": kind, "repoType": kind.upper(), "packageType": "docker",
        "baseConfig": {"modelVersion": 2, "repoLayoutRef": "simple-default",
                       "includesPattern": "**/*"},
        "repoTypeConfig": {}, "packageTypeConfig": {}, "securityConfig": {}
    }


local = template("local")
remote = template("remote")
virtual = template("virtual")
for key in ("docker-staging-local", "docker-release-local"):
    group("local").append(dict(local, key=key))

remote["key"] = "docker-ghcr"
remote["repoTypeConfig"]["url"] = "https://ghcr.io"
remote["repoTypeConfig"]["storeArtifactsLocally"] = True


def replace_fields(node):
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "url" and isinstance(value, str) and "docker.io" in value:
                node[key] = "https://ghcr.io"
            elif key == "enableTokenAuthentication":
                node[key] = "true" if isinstance(value, str) else True
            else:
                replace_fields(value)
    elif isinstance(node, list):
        for child in node:
            replace_fields(child)


replace_fields(remote)
group("remote").append(remote)
virtual["key"] = "docker"
options = virtual["repoTypeConfig"]
members = [key for key, val in options.items()
           if "repo" in key.lower() and isinstance(val, list)]
for key in members or ["repositoryRefs"]:
    options[key] = ["docker-ghcr"]
for key in list(options):
    if "defaultdeployment" in key.lower():
        del options[key]
group("virtual")[:] = [item for item in group("virtual") if item["key"] != "docker"]
group("virtual").append(virtual)
json.dump(config, sys.stdout)
