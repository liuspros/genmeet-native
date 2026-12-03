import { RoomServiceClient } from 'livekit-server-sdk';
import { db, userFrom, fail, HttpError, LIVEKIT_URL, LIVEKIT_KEY, LIVEKIT_SECRET } from '@/lib/live';

// Lecturer taps End class: mark it ended and close the room for everyone.
export async function POST(req: Request) {
  try {
    const u = await userFrom(req);
    const { meetingId } = await req.json();
    const ref = db.doc(`meetings/${meetingId}`);
    const snap = await ref.get();
    if (!snap.exists || snap.data()!.hostUid !== u.uid) throw new HttpError(403, 'Only the lecturer who started this class can end it.');
    await ref.update({ status: 'ended', end: Date.now() });
    try { await new RoomServiceClient(LIVEKIT_URL, LIVEKIT_KEY, LIVEKIT_SECRET).deleteRoom(meetingId); } catch { /* room may already be empty */ }
    return Response.json({ ok: true });
  } catch (e) { return fail(e); }
}
