# Role Structure For Congo MVP

Recommended roles for the first production-ready phase:

- `user`: standard customer on the mobile app
- `agent`: cash-in and cash-out point
- `merchant`: QR payment acceptance
- `support`: backoffice support staff
- `admin`: operations and platform administration

## Product split

Mobile app roles:

- `user`
- `agent`
- `merchant`

Backoffice-only roles:

- `support`
- `admin`

## Database structure

- `profiles`: shared identity, role, KYC tier, account status
- `wallets`: wallet balances
- `transactions`: all money movements
- `transaction_idempotency`: retry protection
- `agents`: agent-specific business data
- `merchants`: merchant-specific business data and QR identity
- `kyc_documents`: KYC uploads and review state
- `audit_logs`: sensitive staff and financial actions

## Congo-focused note

For a Congo-Brazzaville rollout, keep the product simple at first:

- one customer app
- agent points for deposit and withdrawal
- merchant QR payment acceptance
- internal web backoffice for support and admin

Do not mix support or admin workflows into the customer mobile app.
