-- Pause all commerce access for client roles without deleting existing data.
DO $$
DECLARE table_name text;
BEGIN
  FOREACH table_name IN ARRAY ARRAY[
    'business_subscriptions',
    'customer_orders',
    'customer_contact_access_requests',
    'connectify_seller_profiles',
    'connectify_products',
    'connectify_seller_pickup_addresses',
    'connectify_order_items',
    'connectify_delivery_addresses',
    'connectify_shipments',
    'connectify_shipment_events',
    'connectify_courier_webhook_events',
    'connectify_wishlists',
    'connectify_product_reviews',
    'connectify_product_enquiries'
  ]
  LOOP
    EXECUTE format(
      'CREATE POLICY %I ON public.%I AS RESTRICTIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)',
      'Connectify commerce paused',
      table_name
    );
  END LOOP;
END $$;

-- Disable the digital-product storage bucket while preserving avatar storage.
CREATE POLICY "Connectify commerce paused digital product storage"
ON storage.objects
AS RESTRICTIVE
FOR ALL
TO anon, authenticated
USING (bucket_id <> 'connectify-digital-products')
WITH CHECK (bucket_id <> 'connectify-digital-products');

-- Keep business idea/prototype publishing free while subscription features are paused.
CREATE POLICY "Businesses can publish ideas for free"
ON public.product_ideas
FOR INSERT
TO authenticated
WITH CHECK (
  auth.uid() = owner_id
  AND EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.user_type = 'Business'
  )
);

CREATE POLICY "Businesses can update their ideas for free"
ON public.product_ideas
FOR UPDATE
TO authenticated
USING (
  auth.uid() = owner_id
  AND EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.user_type = 'Business'
  )
)
WITH CHECK (
  auth.uid() = owner_id
  AND EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.user_type = 'Business'
  )
);

-- Structured Connectify-only responses to customer needs.
CREATE TABLE public.customer_need_responses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  need_id uuid NOT NULL REFERENCES public.customer_needs(id) ON DELETE CASCADE,
  business_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  message text NOT NULL,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'withdrawn')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT customer_need_responses_unique_business_need UNIQUE (need_id, business_id),
  CONSTRAINT customer_need_responses_message_length
    CHECK (char_length(btrim(message)) BETWEEN 10 AND 2000),
  CONSTRAINT customer_need_responses_no_external_contact
    CHECK (
      message !~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}'
      AND message !~* '(https?://|www\.)'
      AND message !~* '(^|[[:space:]])@[A-Z0-9._]{2,30}'
      AND message !~* '(instagram|facebook|tiktok|snapchat|telegram|whatsapp|discord|linkedin)[[:space:]]*[:/]'
      AND message !~* '[+]?[0-9][0-9 ()-]{7,}[0-9]'
    )
);

ALTER TABLE public.customer_need_responses ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Need participants can view responses"
ON public.customer_need_responses
FOR SELECT
TO authenticated
USING (
  business_id = auth.uid()
  OR EXISTS (
    SELECT 1 FROM public.customer_needs n
    WHERE n.id = customer_need_responses.need_id
      AND n.customer_id = auth.uid()
  )
);

CREATE POLICY "Matching businesses can respond to customer needs"
ON public.customer_need_responses
FOR INSERT
TO authenticated
WITH CHECK (
  business_id = auth.uid()
  AND EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.user_type = 'Business'
  )
  AND EXISTS (
    SELECT 1
    FROM public.customer_needs n
    WHERE n.id = customer_need_responses.need_id
      AND n.status = 'open'
      AND (
        EXISTS (
          SELECT 1 FROM public.business_profile_categories bpc
          WHERE bpc.user_id = auth.uid()
            AND bpc.category_id = n.category_id
        )
        OR EXISTS (
          SELECT 1
          FROM public.profiles p
          JOIN public.categories c
            ON lower(btrim(c.name)) = lower(btrim(p.category))
          WHERE p.id = auth.uid()
            AND p.user_type = 'Business'
            AND c.id = n.category_id
        )
      )
  )
);
