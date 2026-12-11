# docker-bake.hcl
variable "crs-version" {
    # renovate: depName=coreruleset/coreruleset datasource=github-releases
    default = "4.31.0"
}

variable "v4-lts-crs-version" {
    # renovate: depName=coreruleset-v4-lts packageName=coreruleset/coreruleset datasource=github-releases
    default = "4.25.2"
}

variable "crs-versions" {
    default = [
        { tag = "lts",    version = v4-lts-crs-version },
        { tag = "latest", version = crs-version }
    ]
}

# Base images are pinned by digest as well as by tag, so that an image that is
# re-pushed under the same tag (e.g. with security fixes) gets a Renovate PR,
# and thus a new release. Every image has its own digest, so every image has
# its own variable. The value is "<tag>@<digest>"; bake passes it to the
# Dockerfile as a named build context (FROM caddy-base, FROM golang-base, ...).
variable "caddy-image" {
    # renovate: depName=caddy datasource=docker
    default = "2.11.9@sha256:ba5419d52b77fc3e52d78418342ed27f009d9d36dbae790d12a5dfbbde1b4ab7"
}

variable "caddy-builder-image" {
    # renovate: depName=caddy datasource=docker
    default = "2.11.9-builder@sha256:8e55b867a920d1aa86d7889e73a4e06740443d6d8d7c85580f648af860c6169c"
}

variable "coraza-caddy-version" {
    # renovate: depName=corazawaf/coraza-caddy datasource=github-releases
    default = "v2.6.2"
}

# Go build tags Coraza is compiled with, in every image (comma-separated).
# coraza.rule.no_regex_multiline: @rx no longer compiles patterns multi-line,
# so ^ and $ anchor at the whole value as in ModSecurity v2 and CRS expects
# (https://github.com/coreruleset/coreruleset/issues/3277).
variable "coraza-build-tags" {
    default = "coraza.rule.no_regex_multiline"
}

variable "golang-image" {
    # renovate: depName=golang datasource=docker
    default = "1.27@sha256:5f1b98fa02fe396ebce2a0227a0e08309e11792915b9dd2e1f71053d7e7e6666"
}

variable "libcoraza-version" {
    # renovate: depName=corazawaf/libcoraza datasource=github-releases
    default = "v1.8.1"
}

variable "coraza-nginx-version" {
    # renovate: depName=corazawaf/coraza-nginx datasource=github-releases
    default = "0.23.0"
}

variable "coraza-apache-version" {
    # renovate: depName=corazawaf/coraza-apache datasource=github-releases
    default = "0.22.0"
}

variable "nginx-image" {
    # renovate: depName=nginxinc/nginx-unprivileged datasource=docker
    default = "1.30.6@sha256:ec0f7ecb1fbd84959ac114e65fb36074ffc97d4d51db0f18ee925162d889dcef"
}

variable "httpd-image" {
    # renovate: depName=httpd datasource=docker
    default = "2.4@sha256:4824ff345b79cc64bcbde06c90f01437cd1bf3bb017d50b407080c873a3a95a5"
}


variable "REPOS" {
    # List of repositories to tag
    default = [
      #"owasp/coraza-crs",
        "ghcr.io/coreruleset/coraza-crs",
    ]
}

function "major" {
    params = [version]
    result = split(".", version)[0]
}

function "minor" {
    params = [version]
    result = join(".", slice(split(".", version),0,2))
}

function "patch" {
    params = [version]
    result = join(".", slice(split(".", version),0,3))
}

function "tag" {
    params = [tag]
    result = [for repo in REPOS : "${repo}:${tag}"]
}

function "vtag" {
    params = [semver, variant]
    result = concat(
        tag("${major(semver)}-${variant}-${formatdate("YYYYMMDDHHMM", timestamp())}"),
        tag("${minor(semver)}-${variant}-${formatdate("YYYYMMDDHHMM", timestamp())}"),
        tag("${patch(semver)}-${variant}-${formatdate("YYYYMMDDHHMM", timestamp())}")
    )
}

function "lts-tag" {
    params = [semver, variant]
    result = concat(
        tag("${minor(semver)}-${variant}-lts"),
        tag("${patch(semver)}-${variant}-lts")
    )
}

group "default" {
    targets = [
        "caddy-alpine",
        "nginx",
        "apache",
    ]
}

target "docker-metadata-action" {}

target "platforms-base" {
    inherits = ["docker-metadata-action"]
    context="."
    platforms = ["linux/amd64", "linux/arm/v6", "linux/arm/v7", "linux/arm64"]
    labels = {
        "org.opencontainers.image.source" = "https://github.com/coreruleset/coraza-crs-docker"
    }
    args = {
        CORAZA_CADDY_VERSION = "${coraza-caddy-version}"
        CORAZA_BUILD_TAGS = "${coraza-build-tags}"
    }
}

target "caddy-alpine" {
    matrix = {
        crs_entry = crs-versions
    }
    inherits = ["platforms-base"]
    name = "caddy-alpine-${crs_entry.tag}"
    context="."
    dockerfile="caddy/Dockerfile"
    contexts = {
        caddy-base = "docker-image://caddy:${caddy-image}"
        caddy-builder = "docker-image://caddy:${caddy-builder-image}"
    }
    args = {
        CRS_VERSION = crs_entry.version
    }
    tags = concat(
        tag("caddy-alpine"),
        vtag("${crs_entry.version}", "caddy-alpine"),
        equal(crs_entry.tag, "lts") ? lts-tag("${crs_entry.version}", "caddy-alpine") : []
    )
}

target "nginx" {
    matrix = {
        crs_entry = crs-versions
    }
    inherits = ["platforms-base"]
    name = "nginx-${crs_entry.tag}"
    context="."
    dockerfile="nginx/Dockerfile"
    platforms = ["linux/amd64", "linux/arm64"]
    contexts = {
        golang-base = "docker-image://golang:${golang-image}"
        nginx-base = "docker-image://nginxinc/nginx-unprivileged:${nginx-image}"
    }
    args = {
        CRS_VERSION = crs_entry.version
        LIBCORAZA_VERSION = "${libcoraza-version}"
        CORAZA_NGINX_VERSION = "${coraza-nginx-version}"
    }
    tags = concat(
        tag("nginx"),
        vtag("${crs_entry.version}", "nginx"),
        equal(crs_entry.tag, "lts") ? lts-tag("${crs_entry.version}", "nginx") : []
    )
}

target "apache" {
    matrix = {
        crs_entry = crs-versions
    }
    inherits = ["platforms-base"]
    name = "apache-${crs_entry.tag}"
    context="."
    dockerfile="apache/Dockerfile"
    platforms = ["linux/amd64", "linux/arm64"]
    contexts = {
        golang-base = "docker-image://golang:${golang-image}"
        httpd-base = "docker-image://httpd:${httpd-image}"
    }
    args = {
        CRS_VERSION = crs_entry.version
        LIBCORAZA_VERSION = "${libcoraza-version}"
        CORAZA_APACHE_VERSION = "${coraza-apache-version}"
    }
    tags = concat(
        tag("apache"),
        vtag("${crs_entry.version}", "apache"),
        equal(crs_entry.tag, "lts") ? lts-tag("${crs_entry.version}", "apache") : []
    )
}
