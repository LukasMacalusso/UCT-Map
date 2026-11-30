# 📘 Identity Microservice API Documentation

**Base URL**: `/api/identity`

The Identity microservice handles user registration, login, user lookup, and
service health checks.

---

## 🔒 Authentication

The login endpoint returns a JWT for the authenticated user. The current API
configuration validates JWT authentication and authorization middleware. Except
for login and registration, the endpoints below require an `Authorization`
header with a valid JWT.
On every authenticated request the service checks the token's user against the
database: tokens of deleted or suspended users are rejected with
`401 Unauthorized`, and authorization uses the user's current roles instead of
the roles stored in the token. A role change or suspension therefore takes
effect immediately in this service, without waiting for the token to expire.
The token includes the user's full name in the `name` claim and the user's role
in the explicit `role` claim. For example:

```json
{
  "name": "Ana Torres",
  "role": "Student"
}
```

---

## 📑 Table of Contents

1. [Identity](#1-identity)
2. [Health](#2-health)
3. [Testing](#3-testing)

---

## 1. Identity

These endpoints manage user registration, authentication, and user lookup.

Role-management endpoints require the `Admin` role. A suspended user cannot
authenticate until an administrator reactivates the account.

The backend protects the administrator accounts:

- An administrator cannot suspend their own account or remove their own `Admin`
  role (`403 Forbidden`).
- No operation can leave the system without at least one active administrator
  (`409 Conflict`). This also applies to another admin's account and to tokens
  issued before a role change.

### 📌 1.1 Get All Users

- **Route**: `GET /api/identity`
- **Access**: Authenticated users
- **Description**: Returns the registered users. Administrators receive every
  user, including suspended accounts. Other roles only receive active users.

**📤 Success Response (200 OK)**

```json
[
  {
    "userId": "string",
    "name": "Ana Torres",
    "email": "ana@uct.cl",
    "role": "Student"
  }
]
```

---

### 📌 1.2 Login

- **Route**: `POST /api/identity/login`
- **Access**: Public
- **Description**: Authenticates a user and returns a JWT.

**📥 Request Payload (`application/json`)**

```json
{
  "email": "user@uct.cl",
  "password": "Password123!"
}
```

**📤 Success Response (200 OK)**

```json
{
  "userId": "string",
  "email": "user@uct.cl",
  "name": "Ana Torres",
  "token": "jwt"
}
```

`name` is the full name the user registered with. The JWT returned in `token`
includes the same value in the `name` claim and the authenticated user's role in
the `role` claim, so clients can show the real name without parsing the email.

**❌ Error Responses**

- **`400 Bad Request`**: Email or password is missing.
- **`401 Unauthorized`**: The credentials are invalid or the account is
  suspended. Spaces around the email are ignored.

---

### 📌 1.3 Register User

- **Route**: `POST /api/identity/register`
- **Access**: Public
- **Description**: Creates a new user with the `Student` role. Privileged roles
  must be assigned by an administrator through the protected role endpoints.

**📥 Request Payload (`application/json`)**

```json
{
  "name": "Ana Torres",
  "email": "ana@uct.cl",
  "password": "Password123!",
  "role": "Student"
}
```

**📤 Success Response (201 Created)**

```json
{
  "userId": "string",
  "name": "Ana Torres",
  "email": "ana@uct.cl",
  "role": "Student"
}
```

**❌ Error Responses**

- **`400 Bad Request`**: A required field is missing, the requested role is
  not `Student`, or the password does not meet the password policy (the
  `title` says which rule failed). An already registered email returns the
  generic `Unable to register the user.` so the endpoint does not reveal which
  emails exist.

---

### 📌 1.4 Get User by ID

- **Route**: `GET /api/identity/{userId}`
- **Access**: The user themselves or `Admin`
- **Description**: Returns the user identified by `userId`. Users without the
  `Admin` role can only request their own profile.

**📥 Route Parameters**

| Parameter | Type | Required | Description |
| :--- | :--- | :--- | :--- |
| `userId` | `string` | Yes | The Identity user identifier. |

**📤 Success Response (200 OK)**

```json
{
  "userId": "string",
  "name": "Ana Torres",
  "email": "ana@uct.cl",
  "role": "Student"
}
```

**❌ Error Responses**

- **`400 Bad Request`**: The user ID is missing.
- **`403 Forbidden`**: A non-admin user requested another user's profile.
- **`404 Not Found`**: No user exists with the specified ID (only returned to
  administrators).

---

### 📌 1.5 Get User Roles

- **Route**: `GET /api/identity/{userId}/roles`
- **Access**: `Admin`
- **Description**: Returns the roles and suspension state of a user.

**📤 Success Response (200 OK)**

```json
{
  "userId": "string",
  "roles": ["Student"],
  "isSuspended": false
}
```

**❌ Error Responses**

- **`403 Forbidden`**: Caller does not have the `Admin` role.
- **`404 Not Found`**: User not found.

---

### 📌 1.6 Add User Role

- **Route**: `POST /api/identity/{userId}/roles`
- **Access**: `Admin`
- **Description**: Assigns a single role to the specified user.

**📥 Request Payload (`application/json`)**

```json
{
  "role": "Teacher"
}
```

**📤 Success Response (201 Created)**: same object as in 1.5.

**❌ Error Responses**

- **`400 Bad Request`**: Role is missing or invalid.
- **`403 Forbidden`**: Caller does not have the `Admin` role.
- **`404 Not Found`**: User not found.
- **`409 Conflict`**: User already has the specified role.

---

### 📌 1.7 Replace User Roles

- **Route**: `PUT /api/identity/{userId}/roles`
- **Access**: `Admin`
- **Description**: Replaces all assigned roles for the user with the provided list.

**📥 Request Payload (`application/json`)**

```json
{
  "roles": ["Teacher", "ObjectsOfficer"]
}
```

**📤 Success Response (200 OK)**: same object as in 1.5.

**❌ Error Responses**

- **`400 Bad Request`**: Role list is missing or empty. A user must keep at
  least one role.
- **`403 Forbidden`**: Caller does not have the `Admin` role, or the
  administrator tried to drop their own `Admin` role.
- **`404 Not Found`**: User not found.
- **`409 Conflict`**: The change would leave the system without an active
  administrator.

---

### 📌 1.8 Remove User Role

- **Route**: `DELETE /api/identity/{userId}/roles/{role}`
- **Access**: `Admin`
- **Description**: Removes a specific role from the user.

**📤 Success Response (204 No Content)**

**❌ Error Responses**

- **`400 Bad Request`**: Role cannot be removed or is invalid.
  A user must keep at least one role, so removing the last one returns `400`.
- **`403 Forbidden`**: Caller does not have the `Admin` role, or the
  administrator tried to remove their own `Admin` role.
- **`404 Not Found`**: User or role assignment not found.
- **`409 Conflict`**: Removing the role would leave the system without an
  active administrator.

---

### 📌 1.9 Suspend User

- **Route**: `POST /api/identity/{userId}/suspension`
- **Access**: `Admin`
- **Description**: Suspends a user account, preventing subsequent logins.

**📤 Success Response (200 OK)**: same object as in 1.5 (`"isSuspended": true`).

**❌ Error Responses**

- **`403 Forbidden`**: Caller does not have the `Admin` role, or the
  administrator tried to suspend their own account.
- **`404 Not Found`**: User not found.
- **`409 Conflict`**: The user is the last active administrator.

---

### 📌 1.10 Reactivate User

- **Route**: `DELETE /api/identity/{userId}/suspension`
- **Access**: `Admin`
- **Description**: Reactivates a suspended user account.

**📤 Success Response (200 OK)**: same object as in 1.5 (`"isSuspended": false`).

**❌ Error Responses**

- **`403 Forbidden`**: Caller does not have the `Admin` role.
- **`404 Not Found`**: User not found.

---

## 2. Health

These endpoints report the availability of the Identity service and its
database connection.

### 📌 2.1 Service Health

- **Route**: `GET /health`
- **Access**: Public
- **Description**: Returns the current service health status.

**📤 Success Response (200 OK)**

```json
{
  "service": "identity-service",
  "status": "healthy"
}
```

---

### 📌 2.2 Database Health

- **Route**: `GET /health/database`
- **Access**: Public
- **Description**: Checks whether the Identity database can be reached.

**📤 Success Response (200 OK)**

```json
{
  "database": "identity",
  "status": "connected"
}
```

**❌ Error Responses**

- **`503 Service Unavailable`**: The database is unavailable or the connection
  check fails.

---

## 3. Testing

Run from `src/backend/Services/Identity`:

```bash
dotnet test Identity.slnx --collect:"XPlat Code Coverage"
```

- `Identity.UnitTests`: handlers, controllers, domain entities, role seeding,
  dependency injection and Identity services with an in-memory database.
- `Identity.IntegrationTests`: HTTP tests through `WebApplicationFactory`
  (`IdentityApiFactory`) using an in-memory database and a test JWT
  configuration. They cover `200`, `201`, `204`, `400`, `401`, `403`, `404`
  and `409` responses.
- `coverage.runsettings` excludes generated EF Core migrations from coverage.
