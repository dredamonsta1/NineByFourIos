# StanBox — App Store Connect submission drafts

Drafted 2026-11-14 from what the code actually does. Paste into App Store Connect.
The App Privacy answers must agree with `NineByFour/PrivacyInfo.xcprivacy`.

---

## 1. New app record

| Field | Value |
|---|---|
| Platform | iOS |
| Name | StanBox |
| Primary language | English (U.S.) |
| Bundle ID | `com.stanbox` (permanent; must match the Xcode project) |
| SKU | `stanbox-ios` |
| User access | Full access |
| Primary category | Music |
| Secondary category | Social Networking (optional) |

---

## 2. Listing text

**Subtitle** (30 max, 25 used)
```
Rank the artists you stan
```

**Promotional text** (170 max; can be changed any time without a new review)
```
Build your Top 20, pick the best releases of the quarter, and see who fans are really behind. Every ranking on StanBox comes from real fans' lists.
```

**Description**
```
StanBox is where fans rank the artists they stan.

BUILD YOUR TOP 20
Pick the twenty artists you'd put your name behind and put them in order. Your list is your profile — the artists you stan, ranked the way you hear them.

RANKINGS FROM REAL FANS
An artist's place in the rankings comes from how many fans have them in their Top 20. No paid placement, no algorithm deciding for you. Browse by genre and region to find who fans are behind right now.

QUARTERLY PICKS
Every quarter, choose the five releases that mattered most to you. Picks lock after the quarter ends, so your list becomes a record of what you were listening to.

DISCOVER
Hear previews, explore artist pages and albums, get playlists built from your picks, and find out what your Top 20 says about your taste.

FOLLOW THE CONVERSATION
Post, share videos, follow other fans, and message people who stan the same artists.

YOUR LIBRARY
Albums you own on StanBox are in your Library, ready to play.

StanBox is for every genre and is for human artists only.
```

**Keywords** (100 max, comma-separated, no spaces after commas; 99 used. Don't repeat words already in the name or subtitle)
```
music,fans,top 20,ranking,albums,playlist,discover,charts,new music,stan,favorite,artist list,picks
```

**URLs**
| Field | Value |
|---|---|
| Support URL | https://onstanbox.com/support |
| Marketing URL | https://onstanbox.com |
| Privacy Policy URL | https://onstanbox.com/privacy |

**Copyright**: `2026 Andre Wilkinson` (or your company name, if StanBox is registered as one)

---

## 3. App Privacy (the "nutrition label")

**Do you or your third-party partners collect data from this app?** Yes.

For **every** type below, answer:
- Linked to the user's identity: **Yes**
- Used for tracking: **No**

| Apple category → type | Purpose | What it is in StanBox |
|---|---|---|
| Contact Info → **Email Address** | App Functionality | Passwordless login (email + 6-digit code) |
| Identifiers → **User ID** | App Functionality | Username / account id |
| User Content → **Photos or Videos** | App Functionality | Profile picture, photo posts, recorded and uploaded videos |
| User Content → **Audio Data** | App Functionality | Sound recorded with posted videos (the app asks for microphone access) |
| User Content → **Emails or Text Messages** | App Functionality | Direct messages between users |
| User Content → **Other User Content** | App Functionality | Posts, comments, Top 20 lists, quarterly picks |
| Location → **Coarse Location** | Analytics | Country + state/region resolved from the IP address at sign-in; the raw IP is never stored, and the app never asks for location permission |
| Purchases → **Purchase History** | App Functionality | Albums you own, shown in Library |

**Do not declare:**
- **Payment Info**: the app has no checkout. Purchases happen on the website through Stripe, and StanBox never sees card numbers.
- **Precise Location, Contacts, Health, Browsing History, Search History, Diagnostics, Advertising Data**: none of these are collected.
- **Usage Data → Product Interaction**: album plays are counted without a user id, so they're not linked to anyone. If you ever tie plays to users (Story 45's recommendation model would), add this type then.

The manifest declares all eight of these, so the label matches it (Audio Data and Emails or Text Messages were added in #49).

---

## 4. Age rating

Apple's questionnaire, answered for StanBox as it is today:

| Question | Answer |
|---|---|
| User-generated content | **Yes** |
| Messaging and chat | **Yes** |
| Advertising | No |
| Unrestricted web access | No |
| Gambling / contests | No |
| Parental controls / age assurance | No |
| Profanity or crude humor | **Infrequent/Mild** (artist names, album titles and posts can contain it) |
| Mature or suggestive themes | **Infrequent/Mild** (same reason) |
| Alcohol, tobacco, drugs | **Infrequent/Mild** (lyrics culture, album titles) |
| Violence, horror, sexual content, nudity, medical | None |

Your Terms and Privacy Policy require users to be **13 or older**. The rating Apple calculates should come out at 13+ or above. If it comes out lower, override it to 13+ so the store matches your Terms.

---

## 5. App Review information

**Sign-in required:** Yes
- **User name:** the value of `APP_REVIEW_EMAIL`
- **Password:** the value of `APP_REVIEW_CODE`

Get both with:
```
heroku config:get APP_REVIEW_EMAIL APP_REVIEW_CODE -a ninebyfourapi
```

**Contact:** your name, phone and email.

**Notes** (paste and edit)
```
StanBox uses passwordless sign-in. To sign in:
1. Enter the review email above and tap "Send code".
2. No email is needed. Enter the code given in the Password field.
This account always accepts that code, so you won't need access to an inbox.

What to try: Home shows artist rankings. Tap any artist to open their page and play previews. Profile → Top 20 lets you add and reorder artists. Feed lets you post text, photos and video (the camera and microphone are used only to record videos you post).

Purchases: the app contains no purchasing. Albums are bought on our website, and fans who own albums can play them in the Library tab. There are no links or buttons to buy from inside the app.

User-generated content (Guideline 1.2):
- New posts are screened by automated moderation before they appear.
- Any post can be reported from its ••• menu, and any user can be reported or blocked from the ••• menu on their profile. Blocked users can be managed from your Profile.
- Reports are reviewed by the developer within 24 hours, and objectionable content and offending accounts are removed.
- Users agree to the Terms of Use, which prohibit objectionable content, when they sign up.
- Support: https://onstanbox.com/support

Account deletion: Profile tab → scroll to the bottom → "Delete account".
```

### Live rooms (add to the notes from 1.4 on)

Paste this into the notes above, after the user-generated content list:
```
Live rooms (new in 1.4): signed-in users can start a live audio and video room, and others can join to listen and chat. Only the host can speak at first; listeners raise a hand and the host chooses who to bring up.
- Every person in a room has a menu to report or block them. Blocking someone hides them in rooms and blocks them across StanBox.
- The host can move any speaker back to the audience, which cuts their mic and camera, and can end the room for everyone.
- We can end any room from the server, and reported rooms are reviewed within 24 hours like other reports.
- The camera and microphone are used only while you are live or speaking in a room.
To try it: open Rooms, tap Go live, give the room a title, and start.
```

What these notes don't claim, in case Apple asks (all true as of 1.4 (6), 2026-11-29):
- There's no automated moderation of live audio, video or room chat. Posts are screened; rooms are not.
- Anyone signed in can go live. There's no artist-only or approval gate (`POST /rooms` in nineByFourApi `src/routes/rooms.js`).
- Blocking is enforced by the app, which hides the person. The server doesn't stop a blocked user from joining (`POST /rooms/:id/token` doesn't check blocks).
- Ending someone else's room is admin-only through the API (`POST /rooms/:id/end` allows `role = admin`). There's no admin button for it on the web or in the app yet.

---

## 6. Pricing and availability

- **Price:** Free
- **Availability:** start with the **United States only**. The app no longer needs this for the payments rule, since it has no purchasing. The EU would require you to publish trader contact details (address and phone) under the Digital Services Act. You can add more countries later without a new review.

---

## 7. Screenshots

Required (as of Nov 2026): **6.3-inch iPhone with Dynamic Island** (1206 × 2622 portrait, i.e. iPhone 17 Pro). 6.9-inch is optional. 1320 × 2868 shots scale cleanly to 1206 × 2622 with `sips -z 2622 1206`. Upload under **App Previews and Screenshots** (not "Header and Search Results", which takes landscape banners only).

Up to 10 screenshots; 5 is a good number. Suggested order:
1. Home rankings
2. Your Top 20 (profile shrine)
3. Artist page with the preview player
4. Quarterly picks
5. Feed or Library playing

Take them in the **iPhone 17 Pro Max** simulator (⌘S saves a screenshot), signed in as an account with a full Top 20.

---

## 8. To do before submitting

- [ ] **Top up the Gemini credits.** Without them, moderation lets every post through, and the review notes above say posts are screened.
- [x] Review account `appReview` (user 5813) has a 10-artist Top 20 (2026-11-14). No quarterly picks, since a ballot would count toward the public chart. No owned album, since nothing in prod has audio; Library shows its empty state.
- [x] Manifest matches the label (#49)
- [x] Empty Library text says "own", not "buy" (#49)
- [ ] Hand-test on a real device through TestFlight: video recording and posting (#41), and the changes in #45, #47 and #48.
- [ ] Before submitting 1.4 to the App Store: paste the live rooms notes in, and decide whether you need an admin "end room" button first (today it's API-only).
- [ ] Confirm the reports-within-24-hours promise is one you can keep, and that report emails reach you.
