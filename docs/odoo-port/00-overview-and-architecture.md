# Butterfly on Odoo Community + Flutter Mobile — Overview & Architecture

> **Purpose:** Blueprint and prompt-reference architecture for porting **Butterfly (Red Cracker)** from a local Sembast-only Android app into a self-hosted **Odoo Community Edition** server + Web UI (deployed via Docker on **ZimaOS**) paired with the **Flutter Android mobile app** *(no Flutter Web)*.

---

## 1. Strategic Goals

1. **Easy Self-Hosting & Customization on ZimaOS (Odoo Community as Server + Desktop Web UI):**
   - Run a clean **2-container** Docker Compose stack on ZimaOS (`odoo:18` + `postgres:16-alpine`).
   - Use **Odoo Community's native Web UI** as the desktop/browser interface—familiar to customize with standard Odoo Python models, XML views, actions, graphs, pivots, and optional OWL components.
   - Store all financial records in PostgreSQL via Odoo's ORM and all receipt/installment photos in Odoo's filestore (`ir.attachment` / `fields.Image`).
   - Run Gemini AI receipt/installment scanning, recurring-bill cron jobs (`ir.cron`), backups, and business rules server-side in Python.

2. **Proof of Concept: Odoo Community + Flutter Mobile (Enterprise License Workaround):**
   - Demonstrate to stakeholders/management that **Odoo Community** + a **Flutter Mobile App** is a production-ready workaround for **Odoo Enterprise** licensing limitations (specifically replacing the Enterprise-only Odoo Mobile App, mobile-responsive web client, and custom mobile workflows without per-user Enterprise fees).
   - Prove a clean, reusable pattern for work projects:
     - **Odoo Community** = Authoritative PostgreSQL database, ORM, auth/RBAC, filestore, scheduled jobs, desktop back-office Web UI, and server-side AI/business integrations.
     - **Custom HTTP/JSON API Controller** = Thin, versioned REST-style JSON contract (`/api/butterfly/v1/*`) secured by revocable per-device bearer tokens.
     - **Flutter Android App** = Native mobile UX, camera/gallery/share-sheet capture, native OS notification listener forwarding to Odoo, and Android home screen widgets—synced live with Odoo Community.

---

## 2. Target System Architecture

```text
┌────────────────────────────────────────────────────────────────────┐
│  CLIENTS                                                           │
│  ┌──────────────────────────────┐  ┌────────────────────────────┐  │
│  │ Desktop / Browser            │  │ Flutter Android Mobile App │  │
│  │ • Odoo Community Web UI      │  │ • Native Mobile UI         │  │
│  │   (Forms, Lists, Kanban,     │  │ • Camera / Gallery / Share │  │
│  │    Graph, Pivot, Admin)      │  │ • NotificationListener →   │  │
│  │                              │  │   Odoo Webhook             │  │
│  │                              │  │ • Home Screen Widgets      │  │
│  └──────────────┬───────────────┘  └─────────────┬──────────────┘  │
└─────────────────┼────────────────────────────────┼─────────────────┘
                  │ HTTP / HTTPS (LAN / Tailscale) │ HTTPS + Bearer Token
                  ▼                                ▼
┌────────────────────────────────────────────────────────────────────┐
│  ZIMAOS DOCKER STACK (2 Containers)                                │
│                                                                    │
│  ┌──────────────────────────────────────────────────────────────┐  │
│  │ Odoo Community 18 (`odoo:18`) + `butterfly_finance` addon    │  │
│  │ • 13 custom `butterfly.*` ORM models                         │  │
│  │ • Full Odoo Community Web UI (XML Views, Wizards, Pivots)    │  │
│  │ • REST/JSON API (`/api/butterfly/v1/*`) for Flutter Mobile   │  │
│  │ • Server-side Gemini Vision service (key in System Params)   │  │
│  │ • `ir.attachment` Filestore (Receipt & Installment Images)   │  │
│  │ • `ir.cron` Daily Recurring Auto-Logger                      │  │
│  └────────────┬───────────────────────────────┬─────────────────┘  │
│               │ TCP 5432 (internal net)       │ HTTPS Outbound     │
│               ▼                               ▼                    │
│  ┌──────────────────────────┐    ┌──────────────────────────────┐  │
│  │ PostgreSQL 16 Alpine     │    │ Google Gemini API            │  │
│  │ `/DATA/AppData/butterfly │    │ (Receipt & Installment OCR)  │  │
│  │  /pgdata`                │    └──────────────────────────────┘  │
│  └──────────────────────────┘                                      │
└────────────────────────────────────────────────────────────────────┘
```

---

## 3. Recommended Technology Choices

| Layer | Choice | Rationale |
| :--- | :--- | :--- |
| **Odoo Version** | **Odoo 18.0 Community** *(same pattern works on 17.0 / 19.0)* | Official `odoo:18` Docker image, modern Python 3.10+, clean `@http.route` JSON/HTTP support, zero Enterprise dependencies. |
| **Database** | **PostgreSQL 16 Alpine** (`postgres:16-alpine`) | Official Odoo DB engine; guarantees ACID transactions for multi-record settlements and installment mini repayments. |
| **Desktop Web UI** | **Odoo Community Web UI** *(no Flutter Web)* | Native Odoo List/Form/Kanban/Pivot/Graph views + wizards; zero separate web frontend to build or maintain. |
| **Mobile Client** | **Existing Flutter Android App** | Reuses Butterfly's complete Android UI, camera/gallery, share-sheet, home widgets, and `NotificationListenerService`, swapping local Sembast for `OdooApiRepository`. |
| **Gemini SDK (Server)** | `google-genai` (Python) | Runs strictly on Odoo; API key stored in `ir.config_parameter`, never placed on the mobile client. |
| **API Auth** | Per-device **Bearer API Token** (`butterfly.api.token`) | Clean, revocable per-device authentication for Flutter Mobile without XML-RPC boilerplate or CSRF/cookie headaches. |
| **Remote Access** | **Tailscale**, **Cloudflare Tunnel**, or **Nginx Proxy Manager** on ZimaOS | Gives your Android phone secure HTTPS access to Odoo from anywhere outside home Wi-Fi. |

---

## 4. ZimaOS Docker Compose Target Layout (2 Containers)

All persistent volumes live under `/DATA/AppData/butterfly/` so ZimaOS storage & backups manage them cleanly:

```yaml
services:
  db:
    image: postgres:16-alpine
    container_name: butterfly-db
    restart: unless-stopped
    environment:
      POSTGRES_DB: postgres
      POSTGRES_USER: odoo
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
      PGDATA: /var/lib/postgresql/data/pgdata
    volumes:
      - /DATA/AppData/butterfly/pgdata:/var/lib/postgresql/data/pgdata
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U odoo"]
      interval: 10s
      timeout: 5s
      retries: 5

  odoo:
    build:
      context: ./odoo-docker   # FROM odoo:18 + pip install google-genai requests
    container_name: butterfly-odoo
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    ports:
      - "8069:8069"
    environment:
      HOST: db
      USER: odoo
      PASSWORD: ${POSTGRES_PASSWORD}
    volumes:
      - /DATA/AppData/butterfly/odoo-data:/var/lib/odoo   # filestore (receipt photos!)
      - /DATA/AppData/butterfly/config:/etc/odoo          # odoo.conf
      - /DATA/AppData/butterfly/addons:/mnt/extra-addons  # butterfly_finance module
```

> **Note:** Without Flutter Web, you don't need an extra Nginx static-file container or CORS configuration—Odoo serves both its own Web UI and `/api/butterfly/v1/*` directly on port `8069` (placed behind ZimaOS's reverse proxy / Tailscale for HTTPS).

---

## 5. Feature Parity Matrix (Odoo Web UI vs. Flutter Android)

| Feature | Odoo Community Web UI (Desktop) | Flutter Android App (Mobile) |
| :--- | :---: | :---: |
| Receipts, Item Splitting & Multi-Currency Settlements | Full CRUD + inline item list + Settle / Undo actions | Full fast mobile UI (tap-to-tag, batch settle) |
| AI Receipt Scan (Gemini Vision) | Form upload + **"Scan with Gemini"** header button | Camera / Gallery / Share-to-Scan → uploads to Odoo |
| AI Installment Schedule Scan (Multi-Screenshot) | Wizard multi-upload → Odoo Gemini service | Multi-gallery upload → Odoo Gemini service |
| Receipt Photo Storage | Odoo `ir.attachment` filestore (Docker volume) | Uploaded to & fetched from Odoo via Bearer auth |
| Wallets, Credit Cards, Available Limit & Reconciliation | Kanban + List + Form + computed balances | Full mobile UI + credit limit bars |
| Daily Spend Gauge, Monthly Cashflow & Category Analytics | Odoo Graph & Pivot views (optional OWL dashboard) | Custom Flutter Daily Spend Gauge & charts |
| Budgets & Safe-to-Spend | List + Form + computed progress | Full mobile UI |
| Recurring Rules Auto-Logging | **`ir.cron` daily server job** + Log/Skip buttons | Synced from server + manual Log/Skip |
| JSON Backup Import (from existing Butterfly v2 file) | Odoo Import Wizard + API endpoint | File picker upload in Settings |
| Android Bank/E-Wallet Notification Capture | Receives via `/notifications/ingest` + Pending Inbox view | Native `NotificationListenerService` → pushes to Odoo |
| Android Home Screen Widgets | N/A | Synced from Odoo API snapshot cache |

---

## 6. How to Use This Documentation Suite

Feed these files to your AI coding assistant in order:

1. **`00-overview-and-architecture.md`** *(this file)* — Goals, ZimaOS 2-container Docker layout, Odoo + Flutter architecture.
2. **`01-odoo-data-model-and-business-logic.md`** — Exact Odoo ORM schema (13 models), financial invariants, balance math, settlements, installments, recurring cron, server-side Gemini services, and Schema v2 JSON import.
3. **`02-odoo-api-and-backoffice-views.md`** — Full `/api/butterfly/v1/*` JSON/HTTP contract for Flutter Mobile, bearer auth, and rich Odoo Community XML views & security rules.
4. **`03-flutter-client-migration-guide.md`** — Streamlined Android-only Flutter migration guide (`ButterflyRepository`, `OdooApiRepository`, Login/Auth gate, server-side Gemini & photos, Android notification forwarding — zero Flutter Web overhead).
5. **`04-build-prompts.md`** — 9 copy-pasteable sequential prompts (Phases 1–6) with verification steps and management demo guide.
