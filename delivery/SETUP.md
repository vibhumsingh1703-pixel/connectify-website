# Connectify delivery foundation — setup notes

## What this migration adds

- A real seller product catalogue, separate from community product ideas.
- Purchase-time order item snapshots and explicit item/shipping/commission amounts.
- Private purchase-time delivery address snapshots.
- Seller pickup addresses, shipment records, tracking events and a private courier webhook inbox.
- Customer/seller read access only to their own relevant order/shipment information.
- No browser access to customer delivery addresses for sellers or to raw courier webhook payloads.

## Important current boundaries

- This is the database foundation, not a live courier integration.
- Blue Dart remains the selected provider. Live booking and tracking require an approved Blue Dart business account, API credentials, serviceability and agreed commercial terms.
- Keep all Blue Dart credentials in Supabase Edge Function secrets. Never put them in GitHub HTML/JavaScript or a public database row.
- Orders remain server-created. Do not let the browser insert or change payment status, commission, seller payout, AWB numbers or shipment status.
- Seller pickup addresses are visible only to their owning seller through the browser. Customer delivery addresses are visible only to the customer through the browser. Trusted server functions will use service-role access for courier operations.
- This migration does not activate checkout, payment collection, COD, courier booking, courier webhooks or seller settlements.

## Apply

1. Review and merge the pull request.
2. Open the Supabase SQL Editor for the Connectify project.
3. Run the complete migration file at supabase/migrations/202612180006_delivery_marketplace_foundation.sql.
4. Confirm that the seven new tables exist and have RLS enabled.
5. Run the verification SQL below.

```sql
select c.relname as table_name,
       c.relrowsecurity as rls_enabled,
       (select count(*) from pg_policies p
        where p.schemaname='public' and p.tablename=c.relname) as policy_count
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public'
  and c.relname in (
    'connectify_products',
    'connectify_seller_pickup_addresses',
    'connectify_order_items',
    'connectify_delivery_addresses',
    'connectify_shipments',
    'connectify_shipment_events',
    'connectify_courier_webhook_events'
  )
order by c.relname;
```

Expected: all seven rows show rls_enabled = true. The raw webhook inbox intentionally has zero browser policies.

## Next implementation stage

After the migration is applied and verified, connect seller product management, customer product discovery/checkout, customer order tracking, seller fulfilment controls and the secure Admin logistics workspace. Add the Blue Dart Edge Function only after credentials are supplied through Supabase secrets and the provider confirms the account/API access.
