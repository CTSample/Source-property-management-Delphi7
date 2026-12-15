# Acceptance

## Executed

- Pure crypto/money/rules tests passed.
- Firebird 3 compatibility schema/procedure apply passed.
- Isolated seed completed and database invariants passed.

## Manual historical acceptance - not executed

On a licensed historical workstation:

1. Start Firebird 1.5 and confirm loopback-only networking.
2. Initialize the demo database and seed it.
3. Sign in with each synthetic role and verify menu/action authorization.
4. Search/create a customer and property.
5. Create a quote, inspect underwriting referral, and bind.
6. File a claim, set a reserve, add a payment, and exercise approval.
7. Record an invoice payment and verify financial totals.
8. Export/open reports and verify CSV escaping.
9. Run each batch with the batch account and inspect `BATCH_LOG`.
10. Sign out and verify the session is removed.

UI, Firebird 1.5, and IBX results remain unverified until first execution on
the requested environment.
