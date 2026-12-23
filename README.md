# Visora — Smart Visitor Log Management

Visora is a full-stack visitor-management app for residential communities. Residents can
pre-register guests and review arrivals; security staff can register visitors and manage
check-in/check-out; administrators can manage community accounts and see visitor reports.

The app is split into a React + Bootstrap frontend and an Express + MongoDB API.

## What’s included

- Role-aware sign-in and resident registration (admin, resident and security roles).
- Dashboard metrics, recent visitor activity and a seven-day visitor chart.
- Visitor registration with optional photo, searchable/filterable records and CSV export.
- Resident approvals, security check-in/check-out, visitor history and date filtering.
- Community inbox, admin people/role management, and daily/weekly/monthly reports.
- Server-side validation, protected API routes and MongoDB seed data for demonstration.

## Requirements

- Node.js 20.19 or newer (required by the current MongoDB driver).
- MongoDB Community Server running locally, or a MongoDB connection string.
- Windows PowerShell or Command Prompt.

## Run on Windows

Open two terminals in the project folder.

### 1. Configure and seed the API

```powershell
cd backend
Copy-Item .env.example .env
```

Open `backend\.env` and set `JWT_SECRET` to a long, random value. Keep MongoDB running;
the default connection is `mongodb://127.0.0.1:27017/visora`.

```powershell
npm.cmd install
npm.cmd run seed
npm.cmd run dev
```

The API health check is at <http://localhost:5000/api/health>.

### 2. Run the web app

In the second terminal:

```powershell
cd frontend
npm.cmd install
npm.cmd run dev
```

Open <http://localhost:5173>. If the API is hosted elsewhere, copy
`frontend\.env.example` to `frontend\.env` and set `VITE_API_URL`.

## Demo accounts

All seeded demo accounts use the password `Visora123!`.

| Role | Email |
|---|---|
| Administrator | `admin@visora.app` |
| Resident | `resident@visora.app` |
| Security | `security@visora.app` |
| Second resident | `resident2@visora.app` |

Use the login role selector for a quick demo sign-in, or enter the email and password.
Residents who register in the app are assigned the resident role. An administrator can
promote accounts to security or administrator access from **People**.

## Production build

```powershell
cd frontend
npm.cmd run build
```

Set `CLIENT_URL`, `MONGODB_URI`, `JWT_SECRET` and `VITE_API_URL` to deployment-specific
values before hosting. `CLIENT_URL` accepts a comma-separated list of browser origins
(for example, the React frontend and a Flutter web development origin). Visitor photos
are stored as image data in MongoDB; uploads are limited to 3 MB.
