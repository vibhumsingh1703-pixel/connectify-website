ALTER TABLE public.customer_need_responses
  DROP CONSTRAINT IF EXISTS customer_need_responses_no_external_contact;

ALTER TABLE public.customer_need_responses
  ADD CONSTRAINT customer_need_responses_no_external_contact
  CHECK (
    message !~* '[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}'
    AND message !~* '(https?://|www[.])'
    AND message !~* '(^|[[:space:]])@[A-Z0-9._]{2,30}'
    AND message !~* '(instagram|facebook|tiktok|snapchat|telegram|whatsapp|discord|linkedin)[[:space:]]*[:/]'
    AND message !~* '[+]?[0-9][0-9 ()-]{7,}[0-9]'
  );