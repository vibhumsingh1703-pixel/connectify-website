# Customer Dashboard 2.0

This change replaces the Customer workspace only. The public landing page and Business workspace are not modified.

## Supabase migration

After merging the pull request, run `supabase/migrations/202612180001_customer_dashboard_privacy.sql` once in the Supabase SQL Editor.

The migration is additive. It creates:

- `customer_private_profiles`: customer name, full address, city, state, PIN code and contact number. Owner-only by default.
- `customer_orders`: read-only order foundation. Only trusted server-side code may create or update orders.
- `customer_contact_access_requests`: business requests tied to an existing order.
- `connectify_respond_customer_contact_request`: customer-only approval/decline function.

## Contact access rule

A business must have all three:
1. An existing order linking that business and customer.
2. A currently active/trialing Business subscription.
3. The customer's explicit approval of the request.

A subscription by itself never unlocks contact information. RLS on `customer_private_profiles` enforces this rule. The customer dashboard does not expose the private profile to the public profile or chat.

The migration also extends the database message guard to block common attempts to share phone numbers, email/social accounts, PIN codes and home/delivery address details.

## Current functionality boundaries

- Product ideas and reviews use the existing Customer Community tables and page.
- Business collaborations are read from the existing `collaboration_posts` table.
- Chat lists accepted Business connections and uses the existing `messages` table.
- Customer orders are displayed only when real order rows exist.
- Checkout, payment processing, order creation and the Business-side contact-request UI are not activated by this change. No fake orders or payment status are generated.
