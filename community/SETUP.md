# Connectify Customer Community — setup

This release adds the independent page at:

`https://vibhumsingh1703-pixel.github.io/connectify-website/community/`

## Database setup (required once)

After merging the pull request:

1. Open the Connectify Supabase project.
2. Open **SQL Editor** and create a new query.
3. Open `supabase/migrations/202612170003_customer_community.sql` in the merged GitHub repository.
4. Copy the complete SQL file into the Supabase editor and run it.
5. Confirm these five tables appear in Table Editor:
   - `product_ideas`
   - `product_idea_votes`
   - `product_idea_feedback`
   - `customer_product_reviews`
   - `product_idea_follows`

The migration is additive. It creates new tables, indexes, RLS policies and one aggregate-count function. It does not delete or alter existing tables, user accounts, profiles, messages, connections, or notification settings. It does not disable RLS.

## How the community works

- Anyone can browse published ideas and product launches.
- Customers register with the new **Customer** account type.
- Customer accounts can vote, leave idea feedback and review launched products.
- Reviews use self-reported experience labels. They are not marked as verified purchases.
- Business and Service Provider accounts can publish ideas, prototypes, upcoming products and launched products.
- Votes are private at the individual level. The page reads aggregate vote totals through a database function.
- Existing private contact details and chat restrictions remain unchanged.

## Important

The new community page is separate from the main dashboard and Explore page. The introduction page links to it. Customer signup is routed through the existing Connectify authentication flow.

The page does not collect payments or make purchase commitments. Votes indicate interest only, not guaranteed demand or sales.
