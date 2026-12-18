# Connectify marketplace and delivery setup (payments excluded)

## Included in this release
- Free seller storefront registration and seller approval status.
- Physical and digital product catalogue, stock and shipping preferences.
- Product moderation and customer product discovery/search/cart.
- Private digital product storage for seller uploads.
- Customer wishlist and verified-purchase review schema.
- Seller pickup addresses, order item snapshots, delivery address snapshots,
  Blue Dart shipment records and shipment event timelines.
- Protected Admin operations for sellers, product moderation, orders and shipment status.
- Existing customer and business workspaces remain in place.

## Explicitly excluded
Payment gateway integration, checkout/payment capture, COD, payment status handling,
commission calculation, seller payouts, refunds and settlements are not part of this release.
The shop cart is a catalogue/cart experience only; it cannot place an order yet.
Digital customer downloads remain disabled until a separately authorized payment and
entitlement workflow can verify a successful purchase.

## Apply the database migration
Run the complete file:

`supabase/migrations/202612180007_marketplace_delivery_without_payments.sql`

This is additive and rerunnable. It does not drop or rewrite existing customer/community data.
It extends the existing `customer_orders` table without adding payment or commission fields.

## Storage security
The migration creates the private `connectify-digital-products` bucket. Sellers can upload
files only inside their own seller/product folder. Customers and public visitors cannot read
these objects. Do not make this bucket public or generate customer download URLs manually.

## Blue Dart
Blue Dart is the selected carrier. The migration creates shipment, pickup, tracking-event and
webhook-inbox tables. Live pickup booking and provider tracking are not activated because
they require an approved Blue Dart business account, API documentation, credentials and
commercial terms. Store any provider secrets only in Supabase Edge Function secrets.

## Admin
The secure Admin login remains at `/admin/login/`. The new operations workspace is at
`/admin/marketplace/`. Access requires an active administrator membership and AAL2 MFA.
The `admin-marketplace` Edge Function must be deployed for the workspace's protected
server-side operations.

## Verify
After applying the migration, run:

```sql
select c.relname as table_name, c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in (
 'connectify_seller_profiles','connectify_products','connectify_seller_pickup_addresses',
 'connectify_order_items','connectify_delivery_addresses','connectify_shipments',
 'connectify_shipment_events','connectify_courier_webhook_events',
 'connectify_wishlists','connectify_product_reviews'
) order by c.relname;
```

All listed tables should exist with RLS enabled. The webhook inbox and private digital storage
must remain inaccessible to browser customers.