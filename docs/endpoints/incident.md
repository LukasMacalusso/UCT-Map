# Incident API Documentation

**Base URL**: `/api/incident`

Handles the reporting and tracking of campus incidents and complaints, together with the registry of lost objects. Every report is persisted as a **Ticket**, which may optionally reference a previously reported lost object or embed complaint details. Photos are stored as WebP bytes inside the parent document (complaint or lost object) and are served by two dedicated public routes.

---

## Global Authentication

- **Mechanism**: JWT (JSON Web Token), validated by the API Gateway.
- **Header Format**: `Authorization: Bearer <token>`
- **Gateway policy**: everything under `/api/incident/{**catch-all}` requires a valid JWT, except the two photo routes listed in [3. Photos](#3-photos).
- **Service-side policy**: the Incident service trusts the gateway: it reads the claims without validating signature, issuer, audience or lifetime (`Program.cs`). Do not expose port `5003` publicly; all traffic should go through the gateway (`:5000`).
- **Identity in the body**: on create, `userRefId` is overwritten with the `sub` (or `nameid` / `nameidentifier`) claim. A missing or non-GUID `sub` yields `401`. The role claim (`role`) is used by the endpoints described below.

**Access by endpoint**

| Access | Endpoints |
| :--- | :--- |
| Any authenticated user | Create report (JSON/multipart), get report, search reports, delete own report, archive report, create lost object (JSON/multipart), get lost object, search lost objects |
| `Admin`, `ObjectsOfficer` or `ComplaintsOfficer` | Update report status, update lost-object status, delete **any** report or lost object |
| Public (no Bearer required) | `GET .../photos/{photoId}` (both kinds), `GET /health`, `GET /health/ready` |

A student can delete only a document whose `userRefId` matches the JWT `sub`; otherwise the handler returns a forbidden error that the controller maps to `400 Bad Request` (not `403`). Insufficient role on a status update is rejected by MVC authorization before the handler, and returns `403 Forbidden` with Problem Details.

## Conventions

- References to other microservices are plain ids: `userRefId` (Identity) and `structureRefId` (Campus). Lost objects are referenced by their MongoDB `id` (`lostObjectId`). The Incident service only checks that these ids are non-empty GUIDs; it does not query Campus.
- Dates in requests use ISO 8601 with UTC designator: `2026-10-05T10:30:00Z`.
- Enum conventions:
  - **Requests**: integers (`0`..`3`) for `ticketType`, `status`, `complainStatus` and the search filters.
  - **Report responses**: `ticketType` / complaint `status` are integers (default enum serialization).
  - **Lost-object responses**: `status` is the enum **name** as a string (`"Pending"`, `"In_Process"`, `"Resolved"`, `"Canceled"`) and `date` is `DateTime.ToString()`. In MongoDB all enums are stored as strings.
- Handled errors return RFC 7807 Problem Details, e.g. `{ "title": "Structure ID is required." }`.

**`ticketType` / report status (`Tickets`)**
| Value | Name |
| :--- | :--- |
| `0` | `Pending` |
| `1` | `In_Process` |
| `2` | `Resolved` |
| `3` | `Dismissed` |

**Lost object status (`Objectenum`)**
| Value | Name |
| :--- | :--- |
| `0` | `Pending` |
| `1` | `In_Process` |
| `2` | `Resolved` |
| `3` | `Canceled` |

**Complaint status (`Complainenum`)**
| Value | Name |
| :--- | :--- |
| `0` | `Claim` |
| `1` | `Found` |
| `2` | `Match` |
| `3` | `Pickup` |

> Because the ticket and lost-object enums share the numeric values, updating a report with status `3` (`Dismissed`) sets the linked lost object to `3` (`Canceled`). See [5. Status synchronization](#5-status-synchronization).

---

## Table of Contents

1. [Reports](#1-reports)
   1. [Create Report (JSON)](#11-create-report-json)
   2. [Create Report with Images (multipart)](#12-create-report-with-images-multipart)
   3. [Get Report By Id](#13-get-report-by-id)
   4. [Update Report Status](#14-update-report-status)
   5. [Search Reports](#15-search-reports)
   6. [Delete Report](#16-delete-report)
   7. [Archive Report](#17-archive-report)
2. [Lost Objects](#2-lost-objects)
   1. [Create Lost Object (JSON)](#21-create-lost-object-json)
   2. [Create Lost Object with Images (multipart)](#22-create-lost-object-with-images-multipart)
   3. [Get Lost Object By Id](#23-get-lost-object-by-id)
   4. [Update Lost Object Status](#24-update-lost-object-status)
   5. [Search Lost Objects](#25-search-lost-objects)
   6. [Delete Lost Object](#26-delete-lost-object)
3. [Photos](#3-photos)
4. [Health](#4-health)
5. [Status synchronization](#5-status-synchronization)
6. [Image upload rules](#6-image-upload-rules)
7. [End-to-End Test Walkthrough](#7-end-to-end-test-walkthrough)

---

## 1. Reports

*A report (or ticket) submitted by a user about a structure, optionally tied to a lost object or carrying complaint details.*

### 1.1 Create Report (JSON)

- **Route**: `POST /api/incident/reports`
- **Access**: Any authenticated user
- **Content-Type**: `application/json`
- **Description**: Creates a ticket. The author is resolved from the JWT `sub` claim; the `userRefId` field in the body is ignored and overwritten. If `lostObjectId` is provided, the referenced lost object must already exist.

**Request Payload**
```json
{
  "userRefId": "uuid",                  // Ignored: replaced by the authenticated user from the JWT
  "structureRefId": "uuid",             // Required, non-empty GUID
  "ticketType": 1,                      // Required, 0 = Pending ... 3 = Dismissed
  "isActive": true,                     // Required (non-nullable bool; omitting it stores false)
  "reportedAt": "2026-10-05T10:30:00Z", // Required
  "lostObjectId": "string",             // Optional, MongoDB id of an existing lost object
  "complaint": {                        // Optional embedded complaint
    "title": "string",
    "description": "string",
    "status": 0                         // Stored as received (not enum-validated on create)
  }
}
```

**Success Response (201 Created)**
```json
{ "id": "string" }
```
The `Location` header points to [1.3](#13-get-report-by-id).

**Error Responses**
- **`401 Unauthorized`**: Missing/malformed `Authorization` header, or `sub` is not a valid user id.
- **`400 Bad Request`**: Empty `structureRefId`, undefined `ticketType`, a `lostObjectId` that does not exist, or any handled validation error.

---

### 1.2 Create Report with Images (multipart)

- **Route**: `POST /api/incident/reports`
- **Access**: Any authenticated user
- **Content-Type**: `multipart/form-data`
- **Description**: Same as 1.1, but converts the attached images to WebP and embeds them in `complaintDetails.photos`. **Images require the `complaint` object** inside the `request` JSON; otherwise the request is rejected with `400`.

**Form parts**

| Part | Type | Notes |
| :--- | :--- | :--- |
| `request` | text (JSON) | JSON object with the same fields as 1.1. Missing/invalid JSON → `400`. |
| `files` | file(s) | 0–3 JPEG, PNG or WebP images. See [6. Image upload rules](#6-image-upload-rules). |

```
curl -X POST http://localhost:5000/api/incident/reports \
  -H "Authorization: Bearer $TOKEN" \
  -F 'request={"structureRefId":"11111111-1111-1111-1111-111111111111","ticketType":0,"isActive":true,"reportedAt":"2026-10-16T10:30:00Z","complaint":{"title":"Fuga de agua","description":"Baño del 2do piso","status":0}}' \
  -F 'files=@fuga.jpg'
```

**Success Response (201 Created)**: `{ "id": "string" }`, with `Location` pointing to 1.3.

**Error Responses**
- **`400 Bad Request`**: Missing/invalid `request` part, images without `complaint`, invalid enum values, or invalid images.
- **`401 Unauthorized`**: Missing/invalid token.
- **`413 Payload Too Large`**: The multipart body exceeds 20 MB.

---

### 1.3 Get Report By Id

- **Route**: `GET /api/incident/reports/{id}`
- **Access**: Any authenticated user
- **Description**: Returns a single ticket by its MongoDB id. Photo entries in the detail response include the WebP bytes as base64 in `data`; listings return metadata only.

**Success Response (200 OK)**
```json
{
  "id": "string",
  "userRefId": "uuid",
  "structureRefId": "uuid | null",
  "ticketType": 1,
  "isActive": true,
  "reportedAt": "2026-10-05T10:30:00Z",
  "complaintDetails": {
    "title": "string",
    "description": "string",
    "status": 0,
    "photos": [
      {
        "id": "6b0b81d1ce1a54f3e39b6fe1",
        "url": "/api/incident/reports/REPORT_ID/photos/6b0b81d1ce1a54f3e39b6fe1",
        "contentType": "image/webp",
        "width": 560,
        "height": 557,
        "sizeBytes": 53562,
        "createdAt": "2026-11-29T01:37:21.504Z",
        "data": "UklGR..."
      }
    ]
  },
  "lostObjectId": "string | null"
}
```
`complaintDetails` and `photos` are `null` when absent.

**Error Responses**
- **`404 Not Found`**: No ticket exists with that id (or the id is not a valid ObjectId).
- **`400 Bad Request`**: Any other handled error.

---

### 1.4 Update Report Status

- **Route**: `PATCH /api/incident/reports/{id}/report/status`
- **Access**: `Admin`, `ObjectsOfficer`, `ComplaintsOfficer` (see [Global Authentication](#global-authentication))
- **Description**: Updates the ticket status and, when the ticket has complaint details, the complaint status as well. If the ticket references a lost object, that object's status is updated to the same numeric value ([5. Status synchronization](#5-status-synchronization)).

**Request Payload**
```json
{
  "status": 2,          // Required, 0 = Pending ... 3 = Dismissed
  "complainStatus": 1   // Optional, 0 = Claim ... 3 = Pickup; ignored if the ticket has no complaint
}
```

**Success Response (204 No Content)**

**Error Responses**
- **`403 Forbidden`**: The JWT role is not one of the three allowed roles.
- **`400 Bad Request`**: Undefined `status`, undefined `complainStatus` on a ticket that has complaint details, or an update that changes neither the ticket status nor the complaint status (e.g. sending the values already stored).
- **`404 Not Found`**: No ticket exists with that id.

---

### 1.5 Search Reports

- **Route**: `GET /api/incident/reports`
- **Access**: Any authenticated user
- **Description**: Advanced, paged search over tickets. Parameters are combined with `AND`. The JWT user is **not** applied automatically — send `userRefId` explicitly to scope the results. Results are sorted and paginated server side.

**Query Parameters**

| Name | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `userRefId` | `uuid` | — | Exact match with the report author. |
| `structureRefId` | `uuid` | — | Exact match with the structure. |
| `type` | `int` | — | Ticket status: `0` Pending, `1` In_Process, `2` Resolved, `3` Dismissed. Out of range → `400`. |
| `isActive` | `bool` | `true` | ⚠️ Unlike the other filters, this one is **active by default**: omitting it returns only active (`isActive=true`) tickets. Send `isActive=false` for archived/inactive tickets. There is no way to search both at once. |
| `lostObjectId` | `string` | — | Trimmed; blank values are ignored. |
| `location.coordinates` | `double` (×2) | — | Exact match of the `[longitude, latitude]` pair (no geospatial/radius search). Send the array as two repetitions: `location.coordinates=-71.23&location.coordinates=-33.04`. Tickets created via `POST` do not store a location, so this filter only hits seeded tickets. |
| `complaintDetails.title` | `string` | — | Case-insensitive, partial (substring) match; regex characters are escaped. |
| `complaintDetails.description` | `string` | — | Case-insensitive, partial (substring) match. |
| `complaintDetails.status` | `int` | — | `0` Claim, `1` Found, `2` Match, `3` Pickup. Out of range → `400`. |
| `sortBy` | `enum` | `ReportedAt` | `ReportedAt` or `Status`. |
| `descending` | `bool` | `true` | Sort direction. |
| `page` | `int` | `1` | Values `< 1` are clamped to `1`. |
| `pageSize` | `int` | `10` | Clamped to the range `1..10`. |

**Example**
```
GET /api/incident/reports?userRefId=11111111-1111-1111-1111-111111111111&type=0&isActive=true&complaintDetails.title=fuga&sortBy=ReportedAt&descending=true&page=1&pageSize=5
```

**Success Response (200 OK)**
```json
{
  "items": [
    {
      "id": "68f1c2...",
      "userRefId": "11111111-1111-1111-1111-111111111111",
      "structureRefId": "11111111-1111-1111-1111-111111111111",
      "ticketType": 0,
      "isActive": true,
      "reportedAt": "2026-10-16T10:30:00Z",
      "complaintDetails": {
        "title": "Fuga de agua",
        "description": "Baño del 2do piso",
        "status": 0,
        "photos": [
          {
            "id": "6b0b81d1ce1a54f3e39b6fe1",
            "url": "/api/incident/reports/68f1c2.../photos/6b0b81d1ce1a54f3e39b6fe1",
            "contentType": "image/webp",
            "width": 560,
            "height": 557,
            "sizeBytes": 53562,
            "createdAt": "2026-11-29T01:37:21.504Z"
          }
        ]
      },
      "lostObjectId": "68f1c3..."
    }
  ],
  "totalCount": 1,
  "page": 1,
  "pageSize": 5,
  "totalPages": 1
}
```
A query without matches returns `200 OK` with `"items": []` and `"totalCount": 0` (not `404`). `totalPages = ceil(totalCount / pageSize)`.

**Error Responses**
- **`401 Unauthorized`**: Missing/invalid JWT (enforced by the gateway).
- **`400 Bad Request`**: `type` outside the ticket enum (`Invalid type '99'.`), `complaintDetails.status` outside the complaint enum (`Invalid complaint status '99'.`), or an unparsable parameter (`page=abc`, unknown `sortBy`).

---

### 1.6 Delete Report

- **Route**: `DELETE /api/incident/reports/{id}`
- **Access**: The report author (`userRefId` from the JWT) or `Admin`, `ObjectsOfficer`, `ComplaintsOfficer`
- **Description**: Deletes the ticket document. It does **not** delete the linked lost object or its photos.

**Success Response (200 OK)**: empty result body.

**Error Responses**
- **`400 Bad Request`**: The JWT user is neither the author nor a privileged role (the handler's `Forbidden` error is mapped to `400` by the controller).
- **`404 Not Found`**: No ticket exists with that id.

---

### 1.7 Archive Report

- **Route**: `PATCH /api/incident/reports/{id}/archive`
- **Access**: Any authenticated user (there is no role check on this endpoint)
- **Description**: Sets `isActive` without changing the ticket status. Search defaults to `isActive=true`, so archived tickets need `isActive=false` to be found ([1.5](#15-search-reports)).

**Request Payload**
```json
{ "isActive": false }
```

**Success Response (204 No Content)**

**Error Responses**
- **`400 Bad Request`**: The document already has that `isActive` value.
- **`404 Not Found`**: No ticket exists with that id.

---

## 2. Lost Objects

*Registry of items reported lost on campus, each associated with a structure.*

### 2.1 Create Lost Object (JSON)

- **Route**: `POST /api/incident/lost-objects`
- **Access**: Any authenticated user
- **Content-Type**: `application/json`
- **Description**: Registers a lost object with `reportedAt` set to the current UTC time. `status` is stored as received; no enum validation is applied on creation. The author is taken from the JWT and overwrites any `userRefId` in the body.

**Request Payload**
```json
{
  "title": "Mochila negra",             // Required
  "description": "Con un notebook",     // Required
  "status": 0,                          // 0 = Pending ... 3 = Canceled (not validated on create)
  "structureId": "uuid",                // Required, non-empty GUID
  "userRefId": "uuid"                   // Ignored: replaced by the JWT user
}
```
> There is no `photoUrl` field in the current DTO. If sent, it is silently ignored; photos are uploaded as files via 2.2 and served by [3. Photos](#3-photos).

**Success Response (201 Created)**
```json
{ "id": "string" }
```
The `Location` header points to [2.3](#23-get-lost-object-by-id).

**Error Responses**
- **`401 Unauthorized`**: Missing/invalid token or invalid `sub`.
- **`400 Bad Request`**: Empty `structureId` or any handled validation error.

---

### 2.2 Create Lost Object with Images (multipart)

- **Route**: `POST /api/incident/lost-objects`
- **Access**: Any authenticated user
- **Content-Type**: `multipart/form-data`
- **Description**: Same as 2.1, but converts the attached images to WebP and embeds them in the lost-object document. Unlike reports, no extra embedded object is required.

**Form parts**

| Part | Type | Notes |
| :--- | :--- | :--- |
| `request` | text (JSON) | Same fields as 2.1. Missing/invalid JSON → `400`. |
| `files` | file(s) | 0–3 JPEG, PNG or WebP images. See [6. Image upload rules](#6-image-upload-rules). |

```
curl -X POST http://localhost:5000/api/incident/lost-objects \
  -H "Authorization: Bearer $TOKEN" \
  -F 'request={"title":"Mochila negra","description":"Con un notebook","status":0,"structureId":"11111111-1111-1111-1111-111111111111"}' \
  -F 'files=@mochila.jpg'
```

**Success Response (201 Created)**: `{ "id": "string" }`, with `Location` pointing to 2.3.

**Error Responses**
- **`400 Bad Request`**: Missing/invalid `request` part, empty `structureId`, or invalid images.
- **`401 Unauthorized`**: Missing/invalid token.
- **`413 Payload Too Large`**: The multipart body exceeds 20 MB.

---

### 2.3 Get Lost Object By Id

- **Route**: `GET /api/incident/lost-objects/{id}`
- **Access**: Any authenticated user
- **Description**: Looks up a lost object by its MongoDB id and returns its detail, including the photos with the WebP bytes as base64 in `data`.

**Success Response (200 OK)**
```json
{
  "title": "Mochila negra",
  "description": "Con un notebook",
  "date": "11/29/2026 1:37:21 AM",
  "status": "Pending",
  "lostObjectId": "6b0b81d1ce1a54f3e39b6fe3",
  "structureId": "11111111-1111-1111-1111-111111111111",
  "photos": [
    {
      "id": "6b0b81d1ce1a54f3e39b6fe1",
      "url": "/api/incident/lost-objects/6b0b81d1ce1a54f3e39b6fe3/photos/6b0b81d1ce1a54f3e39b6fe1",
      "contentType": "image/webp",
      "width": 560,
      "height": 557,
      "sizeBytes": 53562,
      "createdAt": "2026-11-29T01:37:21.504Z",
      "data": "UklGR..."
    }
  ]
}
```
`photos` is `null` when absent. `status` is a string name and `date` uses `DateTime.ToString()` — see [Conventions](#conventions).

**Error Responses**
- **`404 Not Found`**: No lost object exists with that id (or the id is not a valid ObjectId).
- **`400 Bad Request`**: Any other handled error.

---

### 2.4 Update Lost Object Status

- **Route**: `PATCH /api/incident/lost-objects/{id}/lost/status`
- **Access**: `Admin`, `ObjectsOfficer`, `ComplaintsOfficer`
- **Description**: Updates the status of a lost object and, when an **active** ticket references it, updates that ticket's status to the same numeric value ([5. Status synchronization](#5-status-synchronization)).

**Request Payload**
```json
{ "status": 2 } // Required, 0 = Pending ... 3 = Canceled
```

**Success Response (204 No Content)**

**Error Responses**
- **`403 Forbidden`**: The JWT role is not one of the three allowed roles.
- **`400 Bad Request`**: Undefined `status`, or an update that does not modify the stored document.
- **`404 Not Found`**: No lost object exists with that id.

---

### 2.5 Search Lost Objects

- **Route**: `GET /api/incident/lost-objects`
- **Access**: Any authenticated user
- **Description**: Paged search over lost objects. All parameters are optional and combined with `AND`.

**Query Parameters**

| Name | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `string` | — | Case-insensitive, partial (substring) match; regex characters are escaped. |
| `structureId` | `uuid` | — | Exact match with the structure. |
| `status` | `int` | — | `0` Pending, `1` In_Process, `2` Resolved, `3` Canceled. Out of range → `400`. |
| `sortBy` | `enum` | `ReportedAt` | `ReportedAt`, `Title` or `Status`. |
| `descending` | `bool` | `true` | Sort direction. |
| `page` | `int` | `1` | Values `< 1` are clamped to `1`. |
| `pageSize` | `int` | `10` | Clamped to the range `1..10`. |

**Example**
```
GET /api/incident/lost-objects?title=Mochila&status=0&sortBy=ReportedAt&descending=true&page=1&pageSize=10
```

**Success Response (200 OK)**
```json
{
  "items": [
    {
      "title": "Mochila negra",
      "description": "Con un notebook",
      "date": "11/29/2026 1:37:21 AM",
      "status": "Pending",
      "lostObjectId": "6b0b81d1ce1a54f3e39b6fe3",
      "structureId": "11111111-1111-1111-1111-111111111111",
      "photos": [
        {
          "id": "6b0b81d1ce1a54f3e39b6fe1",
          "url": "/api/incident/lost-objects/6b0b81d1ce1a54f3e39b6fe3/photos/6b0b81d1ce1a54f3e39b6fe1",
          "contentType": "image/webp",
          "width": 560,
          "height": 557,
          "sizeBytes": 53562,
          "createdAt": "2026-11-29T01:37:21.504Z"
        }
      ]
    }
  ],
  "totalCount": 1,
  "page": 1,
  "pageSize": 10,
  "totalPages": 1
}
```
`status` is returned as a **string name** here as well. No matches → `200 OK` with `"items": []`, `"totalCount": 0` and `"totalPages": 0`. `totalPages = ceil(totalCount / pageSize)`.

**Error Responses**
- **`401 Unauthorized`**: Missing/invalid JWT (enforced by the gateway).
- **`400 Bad Request`**: `status` outside `0..3` (`Invalid status '99'.`) or an unparsable parameter.

---

### 2.6 Delete Lost Object

- **Route**: `DELETE /api/incident/lost-objects/{id}`
- **Access**: Owner of the lost object (JWT `sub` matches `userRefId`) or `Admin`, `ObjectsOfficer`, `ComplaintsOfficer`. Like report deletion, authorization is enforced in the handler rather than by a controller role filter.
- **Description**: Deletes the lost-object document. Reports that reference it are not deleted or modified.

**Success Response (200 OK)**: empty result body.

**Error Responses**
- **`400 Bad Request`**: The user is neither the owner nor one of the three allowed roles (the handler returns a forbidden error that the controller maps to `400`).
- **`404 Not Found`**: No lost object exists with that id.

---

## 3. Photos

Photos are embedded in the parent document as WebP bytes. List/search responses include only their metadata (`url`, `contentType`, `width`, `height`, `sizeBytes`, `createdAt`); the `GET` by id responses also include `data` (base64). The `id` is the photo id and the first path segment is the parent id (`lostObjectId` in a lost-object item, `id` in a ticket).

- **Route**: `GET /api/incident/lost-objects/{lostObjectId}/photos/{photoId}`
- **Route**: `GET /api/incident/reports/{ticketId}/photos/{photoId}`
- **Access**: **Public**. These are the only incident routes without the gateway's default authorization policy, because `<img src>` cannot send headers. Direct calls to the service are public too.
- **Success Response**: `200 OK`, `Content-Type: image/webp`, `Cache-Control: public, max-age=31536000, immutable`.
- **Error Responses**: `404 Not Found` if the parent or the photo id does not exist; `400 Bad Request` for any other handled error.

The legacy `photoUrl` field is not produced by this service.

---

## 4. Health

*Internal endpoints for container health checks. They are not exposed through the API Gateway.*

### 4.1 Service Health `[Public]`
- **Route**: `GET /health`
- **Description**: Returns `200 OK` with `{ "service": "incident-service", "status": "healthy" }`.

### 4.2 Readiness / Database Health `[Public]`
- **Route**: `GET /health/ready`
- **Description**: Pings MongoDB. Returns `200 OK` with `{ "service": "incident-service", "status": "ready", "database": "connected" }`, or `503 Service Unavailable` with `{ "service": "incident-service", "status": "unhealthy", "database": "disconnected" }`.

---

## 5. Status synchronization

The two status endpoints keep a linked ticket/lost-object pair aligned:

| Action | Automatic side effect |
| :--- | :--- |
| `PATCH /reports/{id}/report/status` with `status = N` | If the ticket has `lostObjectId`, the lost object's status is set to `N` (cast to `Objectenum`; `3` = `Dismissed` → `Canceled`). |
| `PATCH /lost-objects/{id}/lost/status` with `status = N` | The **first active ticket** (`isActive = true`) referencing that lost object has its `ticketType` set to `N` (cast to `Tickets`; `3` = `Canceled` → `Dismissed`). |
| `PATCH /reports/{id}/report/status` with `complainStatus = M` | If the ticket has complaint details, its complaint status is set to `M`. If it has none, `complainStatus` is ignored (not even validated). |

Deleting one side does not delete the other. Archiving a report only changes `isActive`.

---

## 6. Image upload rules

Applies to both `POST .../reports` and `POST .../lost-objects` when `Content-Type: multipart/form-data`.

| Rule | Value | Error when violated |
| :--- | :--- | :--- |
| Multipart body | 20 MB max | `413 Payload Too Large` |
| Files per request | 3 max | `400` |
| File size | > 0 and ≤ 5 MB each | `400` |
| Total upload (before conversion) | ≤ 15 MB | `400` |
| WebP bytes embedded in the parent | ≤ 14 MB (MongoDB document limit) | `400` |
| Formats | JPEG, PNG, WebP | `400` |
| Pixels | ≤ 40,000,000 | `400` |
| Width | > 1920 px is resized to 1920 px (aspect ratio kept) | — |
| Encoding | WebP, quality 80, `contentType: image/webp` | — |

Validation errors are returned as Problem Details with a Spanish `title` (e.g. `"Se permiten máximo 3 imágenes."`). Report uploads additionally require the `complaint` object in the JSON part.

---

## 7. End-to-End Test Walkthrough

*Full happy path to verify the Incident service: register a user, log in, create a lost object, create a report that references it, then read, update and search both. Every request goes through the API Gateway so the JWT is validated end to end.*

### 7.0 Prerequisites

```bash
docker compose up --build
# or
make up
```

| Service | Direct URL | Through the Gateway |
| :--- | :--- | :--- |
| Gateway | — | `http://localhost:5000` |
| Identity | `http://localhost:5001` | `http://localhost:5000/api/identity/...` |
| Campus | `http://localhost:5002` | `http://localhost:5000/api/campus/...` |
| **Incident** | `http://localhost:5003` | `http://localhost:5000/api/incident/...` |
| Schedule | `http://localhost:5004` | `http://localhost:5000/api/schedule/...` |

> Always use the Gateway (`:5000`). The `/api/incident/*` route requires the `Authorization: Bearer <token>` header, except for the two photo routes in [3. Photos](#3-photos). The Incident service itself does not verify the token signature.

---

### 7.1 Register a user

- **Route**: `POST http://localhost:5000/api/identity/register`
- **Access**: Public

```json
{
  "name": "Ana Torres",
  "email": "ana.prueba@uct.cl",
  "password": "Password123!",
  "role": "Student"
}
```

**Success Response (201 Created)**
```json
{
  "userId": "string",
  "name": "Ana Torres",
  "email": "ana.prueba@uct.cl",
  "role": "Student"
}
```
`role` is optional and defaults to `Student`; public registration only accepts `Student`. Keep the `userId`. To run the status-update steps (7.7 and 7.8) you need a token with `Admin`, `ObjectsOfficer` or `ComplaintsOfficer`, obtained out of band (e.g. an admin assigns the role via `/api/identity/{userId}/roles`). In the script below it is called `ADMIN_TOKEN`.

---

### 7.2 Log in and capture the JWT

- **Route**: `POST http://localhost:5000/api/identity/login`
- **Access**: Public

```json
{ "email": "ana.prueba@uct.cl", "password": "Password123!" }
```

**Success Response (200 OK)**
```json
{ "userId": "string", "email": "ana.prueba@uct.cl", "token": "eyJhbGciOi..." }
```
Send the token as `Authorization: Bearer <token>` on every Incident request except the public photo routes.

---

### 7.3 (Optional) Obtain a `structureId`

The Incident service only validates that the GUID is not empty. Use any non-empty UUID, or fetch a real one with `GET http://localhost:5000/api/campus/structures` and the Bearer token.

---

### 7.4 Create a lost object

- **Route**: `POST http://localhost:5000/api/incident/lost-objects`

```json
{
  "title": "Mochila negra",
  "description": "Con un notebook dentro",
  "status": 0,
  "structureId": "11111111-1111-1111-1111-111111111111"
}
```

**Success Response (201 Created)**: `{ "id": "68f1c2..." }`. Save it as `LOST_ID`; `Location` points to [2.3](#23-get-lost-object-by-id). `photoUrl` is not accepted; use the multipart variant ([2.2](#22-create-lost-object-with-images-multipart)) to attach photos.

---

### 7.5 Create a report (ticket) referencing the lost object

- **Route**: `POST http://localhost:5000/api/incident/reports`

```json
{
  "structureRefId": "11111111-1111-1111-1111-111111111111",
  "ticketType": 0,
  "isActive": true,
  "reportedAt": "2026-10-16T10:30:00Z",
  "lostObjectId": "LOST_ID",
  "complaint": {
    "title": "Fuga de agua",
    "description": "Baño del 2do piso",
    "status": 0
  }
}
```

**Success Response (201 Created)**: `{ "id": "REPORT_ID" }`.

Notes: do not send `userRefId` (it comes from the JWT); `lostObjectId` must exist; `complaint` is optional unless images are attached.

---

### 7.6 Get the report and the lost object

```
GET http://localhost:5000/api/incident/reports/REPORT_ID
GET http://localhost:5000/api/incident/lost-objects/LOST_ID
```
Both return `200 OK` with the detail payloads shown in [1.3](#13-get-report-by-id) and [2.3](#23-get-lost-object-by-id).

---

### 7.7 Update the report status (privileged token)

```
PATCH http://localhost:5000/api/incident/reports/REPORT_ID/report/status
Authorization: Bearer <ADMIN_TOKEN>
```
```json
{ "status": 1, "complainStatus": 1 }
```
**Success Response (204 No Content)**. Sending the already-stored values returns `400`. This also sets `LOST_ID` to status `1` ([5](#5-status-synchronization)).

---

### 7.8 Update the lost object status (privileged token)

```
PATCH http://localhost:5000/api/incident/lost-objects/LOST_ID/lost/status
Authorization: Bearer <ADMIN_TOKEN>
```
```json
{ "status": 2 }
```
**Success Response (204 No Content)**. This also sets `REPORT_ID` to ticket status `2` if it is still active.

---

### 7.9 Search reports

```
GET http://localhost:5000/api/incident/reports?userRefId=USER_ID&type=0&isActive=true&complaintDetails.title=fuga&sortBy=ReportedAt&descending=true&page=1&pageSize=5
```
Returns the paged payload from [1.5](#15-search-reports). Filters are combined with `AND`; `complaintDetails.title` matches partially and case-insensitively; `pageSize` is clamped to `1..10`; no matches → `200 OK` with empty `items`. Remember: `isActive=true` is the default even if the parameter is omitted.

---

### 7.10 Additional queries

- **Search lost objects**: `GET /api/incident/lost-objects?title=Mochila&status=0&page=1&pageSize=10` → paged payload from [2.5](#25-search-lost-objects).
- **Get a photo**: `GET /api/incident/lost-objects/LOST_ID/photos/PHOTO_ID` → `200 image/webp` (public).
- **Delete report** (author or privileged role): `DELETE /api/incident/reports/REPORT_ID` → `200 OK`.
- **Delete lost object** (privileged role only): `DELETE /api/incident/lost-objects/LOST_ID` → `200 OK`.
- **Archive a report**: `PATCH /api/incident/reports/REPORT_ID/archive` with `{ "isActive": false }` → `204 No Content`; search it back with `isActive=false`.
- **Health** (direct to the service, not exposed by the Gateway):
  - `GET http://localhost:5003/health` → `{ "service": "incident-service", "status": "healthy" }`
  - `GET http://localhost:5003/health/ready` → checks MongoDB connectivity.

---

### 7.11 Copy-paste script (bash + curl + jq)

```bash
BASE=http://localhost:5000

# 1) Register (public registration always creates a Student)
curl -s -X POST $BASE/api/identity/register -H "Content-Type: application/json" \
  -d '{"name":"Ana Torres","email":"ana.prueba@uct.cl","password":"Password123!"}' | jq

# 2) Login -> JWT
TOKEN=$(curl -s -X POST $BASE/api/identity/login -H "Content-Type: application/json" \
  -d '{"email":"ana.prueba@uct.cl","password":"Password123!"}' | jq -r .token)

# Required for steps 6 and 7 only: a JWT with Admin/ObjectsOfficer/ComplaintsOfficer.
# Assign the role with an admin token first, then log in with that user:
# ADMIN_TOKEN="<privileged-token>"

# 3) Create lost object
LOST_ID=$(curl -s -X POST $BASE/api/incident/lost-objects \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"title":"Mochila negra","description":"Con un notebook","status":0,"structureId":"11111111-1111-1111-1111-111111111111"}' | jq -r .id)
echo "LOST_ID=$LOST_ID"

# 4) Create report referencing the lost object
REPORT_ID=$(curl -s -X POST $BASE/api/incident/reports \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d "{\"structureRefId\":\"11111111-1111-1111-1111-111111111111\",\"ticketType\":0,\"isActive\":true,\"reportedAt\":\"2026-10-16T10:30:00Z\",\"lostObjectId\":\"$LOST_ID\"}" | jq -r .id)
echo "REPORT_ID=$REPORT_ID"

# 5) Read the report and the lost object
curl -s $BASE/api/incident/reports/$REPORT_ID -H "Authorization: Bearer $TOKEN" | jq
curl -s $BASE/api/incident/lost-objects/$LOST_ID -H "Authorization: Bearer $TOKEN" | jq

# 6) Update report status (needs ADMIN_TOKEN; skip if you do not have one)
curl -s -o /dev/null -w "report status -> %{http_code}\n" -X PATCH $BASE/api/incident/reports/$REPORT_ID/report/status \
  -H "Authorization: Bearer ${ADMIN_TOKEN:-$TOKEN}" -H "Content-Type: application/json" -d '{"status":1}'

# 7) Update lost object status (needs ADMIN_TOKEN; skip if you do not have one)
curl -s -o /dev/null -w "lost object status -> %{http_code}\n" -X PATCH $BASE/api/incident/lost-objects/$LOST_ID/lost/status \
  -H "Authorization: Bearer ${ADMIN_TOKEN:-$TOKEN}" -H "Content-Type: application/json" -d '{"status":1}'

# 8) Search reports (advanced query)
curl -s -G $BASE/api/incident/reports \
  -H "Authorization: Bearer $TOKEN" \
  --data-urlencode "type=0" \
  --data-urlencode "isActive=true" \
  --data-urlencode "complaintDetails.title=fuga" \
  --data-urlencode "sortBy=ReportedAt" \
  --data-urlencode "descending=true" \
  --data-urlencode "page=1" \
  --data-urlencode "pageSize=10" | jq

# 9) Search lost objects
curl -s -G $BASE/api/incident/lost-objects \
  -H "Authorization: Bearer $TOKEN" \
  --data-urlencode "title=Mochila" \
  --data-urlencode "status=1" | jq

# 10) Archive the report and search it back
curl -s -o /dev/null -w "archive -> %{http_code}\n" -X PATCH $BASE/api/incident/reports/$REPORT_ID/archive \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d '{"isActive":false}'
curl -s -G $BASE/api/incident/reports --data-urlencode "isActive=false" \
  -H "Authorization: Bearer $TOKEN" | jq
```

---

### 7.12 Common errors

| Status | Cause |
| :--- | :--- |
| `401 Unauthorized` | Missing/malformed `Authorization` header, or the JWT `sub` is not a valid user id. |
| `403 Forbidden` | Role is not `Admin`/`ObjectsOfficer`/`ComplaintsOfficer` on a status update or on a lost-object delete. |
| `400 Bad Request` | Empty `structureRefId`/`structureId`, `ticketType`/`status` out of range, invalid image, invalid multipart `request`, a `lostObjectId` that does not exist, no actual document change, or a report delete by a non-owner/non-privileged user. |
| `400 Bad Request` (search) | `type`, `status` or `complaintDetails.status` outside its enum, or an unparsable parameter (`page=abc`, unknown `sortBy`). |
| `404 Not Found` | The report, lost object or photo id does not exist. |
| `413 Payload Too Large` | Multipart body over 20 MB. |

> **Postman note**: the request `03. Incident Service > Create Lost Object Report (Validation)` in `tests/postman/uct-map.collection.json` sends `location`/`date` and `photoUrl`, which do not match the current DTOs. Use the payloads from [2.1](#21-create-lost-object-json) and [1.1](#11-create-report-json) instead.
