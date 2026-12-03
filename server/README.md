# GenMeet live class server routes (LiveKit)

Copy `server/lib/live.ts` and `server/app/api/live/*` into the Next.js server project (the one that already has `/api/meetings`).
Paths assume the App Router and an `@/` alias. If you use the Pages Router, the logic is identical, just wrap it in `handler(req, res)`.

1. `npm i livekit-server-sdk firebase-admin`
2. Create a free project at https://cloud.livekit.io and copy its URL, API key and secret.
3. Vercel environment variables:
   - `LIVEKIT_URL` (starts with `wss://`)
   - `LIVEKIT_API_KEY`
   - `LIVEKIT_API_SECRET`
   - `FIREBASE_SERVICE_ACCOUNT` (only if you do not already have an admin init; see ADAPT 1 in `live.ts`)
4. Open `live.ts` and fix the three lines marked ADAPT (admin init, token check, where phone tokens live).
5. Redeploy.

Routes
- `POST /api/live/start`  lecturer: creates the class (mode `live`) and rings the course
- `POST /api/live/token`  anyone in the course: returns a LiveKit token (students cannot publish)
- `POST /api/live/end`    lecturer: ends the class and closes the room
