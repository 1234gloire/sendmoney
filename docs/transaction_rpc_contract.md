# Transaction RPC Contract

This mobile client now treats the backend as the source of truth for transaction PIN validation.

## Required RPC parameters

Every money movement RPC must accept these parameters in addition to its business fields:

- `p_pin_hash`: SHA-256 hash of the 4-digit transaction PIN sent by the mobile app.
- `p_idempotency_key`: client-generated unique key for the current transaction attempt.

The current app sends these fields to:

- `transfer_funds`
- `agent_cashin`
- `agent_cashout`
- `merchant_payment`

## Expected backend behavior

- Validate `p_pin_hash` on the server against the authenticated user's stored transaction PIN.
- Reject invalid PIN attempts before any balance mutation.
- Enforce idempotency on `p_idempotency_key` for each authenticated initiator and operation payload.
- Return the same business result for safe retries of the same accepted transaction.
- Do not permanently consume the idempotency key for failures that happen before validation passes, such as invalid PIN or malformed input.

## Current limitation

The mobile app still hashes the PIN on-device before sending it because the current schema already stores `profiles.pin_hash`.
This is a transition step.

For a stronger production setup, move to:

- server-side PIN hashing with Argon2 or bcrypt
- salted hashes never computed in the mobile client
- RPCs or an application backend that compare the raw PIN inside trusted infrastructure only
