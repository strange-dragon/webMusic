# Deployment Docs Consolidation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Consolidate deployment instructions into one Chinese guide with a copy-ready Compose configuration for Dockge-style online deployment.

**Architecture:** Keep the existing Compose files unchanged. Rewrite `DEPLOY.zh-CN.md` as the single source of deployment truth, embedding the current Compose YAML and explaining Dockge path handling. Reduce both README deployment sections to links.

**Tech Stack:** Markdown documentation, Docker Compose, Dockge, GHCR.

**Spec:** `docs/superpowers/specs/2026-12-05-compose-deployment-docs-design.md`

## Global Constraints

- The embedded Compose YAML must match repository `docker-compose.yml`.
- The primary image is `ghcr.io/strange-dragon/webmusic:latest`.
- No `curl` download step for `docker-compose.yml` in the deployment guide.
- The guide must say Dockge resolves relative bind-mount paths from the stack directory and that users should set NAS-real paths.
- Both READMEs link to `DEPLOY.zh-CN.md`.
- Do not modify `docker-compose.yml` or `docker-compose.build.yml`.

## Review Focus

- Dockge pasted YAML: every field needed to run the service is present; tested by diffing the documented YAML against `docker-compose.yml`.
- Path handling: users do not assume `./music` and `./data` point to convenient host paths; tested by reading the path paragraph and checking it names stack-directory resolution and NAS-real paths.
- Image pull: users do not build locally on the primary path; tested by checking the guide says images are pulled and `pull_policy: always` remains in YAML.
- Configuration overrides: PUID/PGID, port, timezone, public URL and repo URL remain discoverable; tested by checking the environment table.
- Source-build fallback: developer build remains available but secondary; tested by checking the section ordering and build override command.

---

### Task 1: Rewrite the deployment guide

**Files:**
- Modify: `DEPLOY.zh-CN.md`

**Interfaces:**
- Consumes: `docker-compose.yml` current service definition.
- Produces: single deployment guide with inline Compose YAML.

- [ ] **Step 1: Replace the deployment section through the update section**

Rewrite the opening so the guide is the single deployment document. Remove the `curl -fsSL ... -o docker-compose.yml` step. Add a complete Compose YAML block copied from `docker-compose.yml`, with the image default written as `ghcr.io/strange-dragon/webmusic:latest`. Explain Dockge new-stack workflow: paste YAML, Set volume paths, set port, deploy; the tool pulls the GHCR image automatically.

- [ ] **Step 2: Update surrounding configuration and operations sections**

Keep and adjust the existing PUID/PGID, `.env` alternative, environment-variable table, first admin password, GHCR visibility, update and reverse-proxy guidance. State that in Dockge, relative `./music` and `./data` resolve from the stack directory and should be changed to NAS-real paths. Keep `YPM_PUBLIC_URL` and `YPM_REPO_URL` documented.

- [ ] **Step 3: Keep source-build fallback at the end**

Preserve the source-build section with `flutter pub get`, `flutter build web --release` and `docker compose -f docker-compose.yml -f docker-compose.build.yml up -d --build`. Keep UID/GID, HTTPS, backup and browser-capability sections, adjusting links only where needed.

- [ ] **Step 4: Verify the document manually**

Run: `git diff -- DEPLOY.zh-CN.md`
Expected: no `curl` download step, inline YAML matches `docker-compose.yml`, primary flow uses pulled GHCR image, source build remains secondary.

- [ ] **Step 5: Commit**

```bash
git add DEPLOY.zh-CN.md
git commit -m "docs: consolidate deployment guide around online compose"
```

### Task 2: Point READMEs to the single guide

**Files:**
- Modify: `README.md:27-31`
- Modify: `README.zh-CN.md:28-32`

**Interfaces:**
- Consumes: `DEPLOY.zh-CN.md` as the deployment guide.
- Produces: short deployment entry points in both READMEs.

- [ ] **Step 1: Replace the English README Deploy section**

Change the section to say this branch is browser/NAS-only and deployment instructions live in the single [deployment guide](DEPLOY.zh-CN.md). Remove any source-build step from this section.

- [ ] **Step 2: Replace the Chinese README deployment section**

Use the same concise entry pointing to [部署说明](DEPLOY.zh-CN.md). Remove duplicated source-build commands from that section.

- [ ] **Step 3: Verify both links and diff**

Run: `git diff -- README.md README.zh-CN.md`
Expected: both deployment sections link to `DEPLOY.zh-CN.md`; no duplicate deployment steps.

- [ ] **Step 4: Commit**

```bash
git add README.md README.zh-CN.md
git commit -m "docs: link both readmes to deployment guide"
```
