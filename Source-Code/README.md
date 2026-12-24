# Visora Flutter app

This Flutter app uses Visora's blue/purple theme and logo. It includes login and
resident registration, secure JWT session restoration, role-aware navigation, a
server-backed visitor dashboard, the logo preview, and Help & Support.

## Run

From this directory:

```powershell
flutter pub get
flutter run --dart-define=VISORA_API_URL=http://10.0.2.2:5000/api
```

`10.0.2.2` reaches the host machine from an Android emulator. Use
`http://localhost:5000/api` for desktop, or the development machine's LAN address
for a physical device. For Flutter web, add the browser origin to the backend's
comma-separated `CLIENT_URL` setting. Start and configure the backend as described
in the repository root [`README.md`](../README.md).

## Authentication and roles

Login and registration call the existing `/api/auth` endpoints. The access token is
stored with `flutter_secure_storage`; on startup the app validates a saved token
through `/api/auth/me`. New self-registered accounts are Residents, as enforced by
the backend. Admin and Security roles must be provisioned by an authorized
administrator. The app derives permissions from the authenticated user's server
response and the backend enforces them on protected routes.

The dashboard loads real counts and recent visitor records from
`GET /api/dashboard`. It reports loading and API errors rather than substituting
sample statistics. Residents receive their own visitor scope from the backend.

## Visitor pre-registration

Residents can submit a visitor name, phone, purpose, arrival date/time, and
expected departure date/time. The request is attached to the resident's account
and home unit, starts as pending, and is sent to an Admin for review. Residents
can view their request statuses; Admins can review all pre-registration requests
and approve or reject pending requests.

This flow uses the existing visitor collection with the
`/api/visitors/pre-registrations` endpoints. The backend stores the expected
departure and marks records from this flow separately, while preserving the
existing visitor APIs and web approval behavior.

The Help & Support screen reuses the saved JWT for support-request submission and
tracking. Admin request management remains protected by the backend's admin role
check.

## Visitor QR passes

An Admin or the resident who owns an approved pre-registration can generate a
pass. The QR contains only a cryptographically random token; the backend stores
its SHA-256 hash and checks approval, validity dates, and use status when a
Security or Admin user scans it. A valid pass can record check-in and then
check-out; it is marked used after checkout. Generating a replacement invalidates
the previous code.

Camera permission is requested only after an authorized user starts the scanner.
Android declares camera permission in the app manifest. The scanner package
supports Android, iOS, macOS, and Web; Windows desktop displays an unsupported
platform message instead of opening the camera. This workspace currently has no
iOS runner; add `NSCameraUsageDescription` to its `Info.plist` if an iOS target
is added later.

The digital visitor pass screen displays the server-issued QR and schedule for
the authorized Resident or Admin. It can share or download a PNG of the QR with
its validity window; contact details and account credentials are excluded.
Sharing requires confirmation because anyone holding the QR can present the
pass. Pending and rejected requests do not receive a QR pass. Expiry is shown
using the device clock, while the server remains authoritative during scanning.
The screen refreshes the issued pass status through the scoped
`GET /api/visitors/pre-registrations/:id/pass-status` endpoint without
requesting or replacing its QR token.

## Visitor notifications

The Notifications destination displays authenticated, persistent visitor events
from MongoDB, filtered to the signed-in user's inbox. Residents receive approval,
rejection, check-in and check-out updates; Admins receive pending request and
visitor activity alerts; Security receives approved visitor, activity and
upcoming-arrival alerts. Notifications can be filtered and marked read
individually or all at once, and the navigation badge reflects the server's
unread count.

The API deduplicates each event per recipient. A backend job creates one
in-app reminder for Security within 30 minutes of an approved pre-registration's
arrival. The job runs in the API process and requires the existing MongoDB and
`JWT_SECRET` configuration. No push-notification provider or additional
credential is used; notifications appear when the app can reach the API.

## Visitor history and reports

The Flutter History destination combines visitor history and reports without
duplicating navigation entries. History search/date/status filters use the
authenticated `GET /api/visitors` endpoint. Residents receive only their own
records; Admin and Security results follow the backend's existing staff scope.
The Reports tab uses the existing `GET /api/dashboard/reports` endpoint for
real daily, weekly and monthly aggregates and status counts. CSV export includes
the currently authorized, filtered history records and uses the system share or
download flow.

## Smart parking management

Parking slots and assignment history are stored by the authenticated
`/api/parking` endpoints. Admins manage slots, Admins and Security assign
approved visitors, and Residents see availability plus their own assignment
history. Vehicle registration/type/model are saved on the linked visitor record.
Parking is reserved on assignment, becomes occupied on visitor check-in, and is
released on check-out. Slot updates and assignment claims use conditional
MongoDB writes to prevent two active assignments from claiming one slot.

Dashboard parking totals come from active parking-slot records. No additional
environment variables are required; the existing MongoDB and `JWT_SECRET`
configuration must be set.

## Emergency and incident management

Authenticated residents, Security and Admin users can report incidents through
`/api/incidents`. Resident records are scoped to their own reports; Security and
Admin can review the community incident log and update statuses. The incident
list is paginated. Status history and a notification outbox are stored in
MongoDB; a retry job delivers deduplicated in-app notifications through the
existing notification collection. Admin dashboard incident totals are server
aggregates. Optional JPEG, PNG or WebP images are stored with the incident
record and returned only from authorized incident detail requests.

The incident screen clearly states that Visora is not an emergency-response
service. For immediate danger, users are directed to contact local emergency
services. Image selection uses the Flutter `image_picker` plugin; no additional
backend credentials or environment variables are required.
