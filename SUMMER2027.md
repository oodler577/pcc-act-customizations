# Summer 2027 edition and Winter 2026 archive

July 3–4, 2027 in Austin, Texas and online. Times use America/Chicago.
The Summer 2027 edition has its own ACT configuration and home page.
The main site and current conference navigation promote Summer 2027.
Winter 2026 retains its edition and links to its published schedule.
No Summer 2027 artwork or unconfirmed attendee price is included.

## Deploy

Pull the repository on the ACT server. Use your existing ACT administrator
login when prompted. Create the edition before directing traffic to it.

```bash
cd /opt/pcc-act-styles
git pull --ff-only https://github.com/oodler577/pcc-act-customizations.git master
read -r -p 'Existing ACT administrator login: ' PCC_ADMIN
perl scripts/create-conference.pl /home/sciperlconf/act/deploy --edition summer2027 --admin-login "$PCC_ADMIN" &&
perl scripts/setup-home-proxy.pl --current summer2027 /home/sciperlconf/proxy /home/sciperlconf/act/deploy &&
./scripts/apply-theme.sh /home/sciperlconf/act/deploy conference &&
./scripts/apply-theme.sh /home/sciperlconf/act/deploy winter2026
```

If the edition already exists, do not recreate it: apply its theme instead,
and then configure the proxy and refresh the general and winter pages.
The helper verifies the existing proposal image hashes. No rebuild is needed
if the previously deployed image matches. It creates a new edition with the
named administrator and tracks, without copying registrations or talks.
Registration and proposals open for the new edition. Payments and the public
schedule stay disabled pending organizer arrangements. Existing edition data
and registrations are unchanged. The public /register and /newtalk routes
point to Summer 2027. Existing Winter talks remain editable in their edition.

Verify the homepage, the two edition pages, shared speaker FAQ, and the
redirect destinations. The setup and theme helpers print backup paths.
