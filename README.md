# RouteVoice: install using only your iPhone (use Safari)

## Accounts and costs
- Apple Developer Program: US$99/year (required for TestFlight).
- Google Cloud: needs a card. Routes API has a free monthly allowance (10,000 basic requests when last checked); one trip = one request.
- GitHub: free. Codemagic: free monthly build minutes on a personal account.
Prices change, so check each sign-up page.

## Steps
1. **Apple:** get the "Apple Developer" app, Account > Enroll. Approval can take a few days.
2. **Pick an ID** such as com.janesmith.routevoice.
3. developer.apple.com/account > Identifiers > + > App IDs > App. Enter that ID.
4. appstoreconnect.apple.com > Apps > + > New App (iOS). Choose the same ID and a unique name.
5. App Store Connect > Users and Access > Integrations > App Store Connect API > + (role: App Manager). Download the .p8 file (once only). Note the Key ID and Issuer ID.
6. **GitHub:** create a private repository. Add file > Upload files: upload every file from this chat (no folders needed). Then edit codemagic.yaml and replace com.yourname.routevoice with your ID.
7. **Codemagic** (codemagic.io): sign in with GitHub, add the repository.
   - Team settings > Integrations > Developer Portal: add the .p8 key, naming it exactly **routevoice**.
   - Team settings > Code signing identities > iOS certificates: Generate certificate (Apple Distribution).
8. developer.apple.com > Profiles > + > App Store Connect: select your ID and that certificate, then save.
9. Codemagic > Code signing identities > iOS provisioning profiles > Fetch profiles > select it.
10. Start new build > "RouteVoice to TestFlight".
11. App Store Connect > your app > TestFlight: create an Internal Testing group and add yourself. Install the TestFlight app and tap Install. Each build lasts 90 days; then run step 10 again.

## Google key (console.cloud.google.com)
1. Create a project, turn on billing, enable **Routes API**.
2. Credentials > Create API key. Application restriction: **iOS apps** (your ID). API restriction: **Routes API only**.
3. Routes API > Quotas: set a low daily limit (e.g. 50). Add a budget alert under Billing.
4. Paste the key into the app. It is kept in the iPhone Keychain, never in the code.

## Better voice
Settings > Accessibility > Read & Speak (or Spoken Content) > Voices > English: download an Enhanced or Premium voice.

## Permissions
No location, microphone or notification permission is needed.

## Test on your iPhone
Short trip, press Play, lock the screen: prompts should continue. Try Pause, Resume, Skip, Restart and 2x. A phone call pauses it; press Play to resume.

## Good to know
- Speed changes the car, not the voice. The car waits briefly if a prompt is still speaking, so nothing overlaps.
- Traffic, lane guidance and Google's own voice are not included.
- For personal use. Sharing it publicly needs Terms of Use, a Privacy Policy and Apple review (the silent background audio may be rejected).
- If a build fails, paste the red error text into the chat.
