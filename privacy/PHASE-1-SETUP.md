# Connectify privacy and chat-safety setup

## Apply the database migration

After merging this pull request:

1. Open the Supabase project SQL Editor.
2. Open `supabase/migrations/202612170002_private_contacts_and_chat_guard.sql` in GitHub.
3. Copy the complete SQL file into a new SQL Editor query.
4. Run it once and confirm Supabase reports success.

The migration is additive. It creates the owner-private `private_contact_details` table, applies owner-only RLS, copies existing Instagram values from `profiles` into that private table, blanks the old public Instagram field, prevents it from being repopulated, and adds a database trigger to reject contact details in chat inserts/updates.

## Privacy behavior

- Phone, personal email, Instagram and WhatsApp details are stored separately from public profiles.
- RLS currently allows each signed-in user to read and edit only their own contact record.
- The optional Premium-sharing preference defaults to off.
- **No Premium user can read another user's contact details yet.** The preference only records the owner's future choice; Premium access remains disabled until a separate entitlement-checked server endpoint is designed and launched.
- Existing Instagram profile data is copied to private storage before the public profile field is blanked.
- Direct Instagram URLs in the public website field are blanked during migration and rejected by the profile editor.

## Chat safety

The website checks messages before sending for quick feedback. A PostgreSQL trigger independently checks every message insert/update, so bypassing the website UI does not bypass the database rule.

The filter detects common email addresses, common `[at]` / `[dot]` email obfuscation, phone-like numeric sequences, Instagram URLs and @handles. A heuristic cannot guarantee detection of every disguised attempt, screenshots, or content embedded in images. It may also flag some long numeric reference strings. Do not treat this as a complete moderation or identity-verification system.

## Verification after setup

1. Open Manage Profile and add a test contact detail.
2. Save, close and reopen Manage Profile; confirm the detail remains visible to its owner.
3. Open Explore from a different account and confirm Instagram/contact details are not shown.
4. In a test chat, try a test email, phone-like number and Instagram handle; each should be rejected.
5. Confirm ordinary text still sends successfully.
