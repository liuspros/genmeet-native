import { AccessToken } from 'livekit-server-sdk';
import { db, userFrom, fail, HttpError, LIVEKIT_URL, LIVEKIT_KEY, LIVEKIT_SECRET } from '@/lib/live';

// Gives the caller a room token. THIS is where students are locked out of camera and mic:
// canPublish is false for everyone except the lecturer who started the class.
export async function POST(req: Request) {
  try {
    const u = await userFrom(req);
    const { meetingId } = await req.json();
    const snap = await db.doc(`meetings/${meetingId}`).get();
    if (!snap.exists || snap.data()!.mode !== 'live') throw new HttpError(404, 'Class not found.');
    const m = snap.data()!;
    if (m.status === 'ended' || m.status === 'cancelled' || Date.now() > m.end) throw new HttpError(410, 'This class has ended.');
    const isHost = m.hostUid === u.uid;
    if (!isHost && !u.courses.includes(m.classCode)) throw new HttpError(403, 'You are not in this course.');

    const at = new AccessToken(LIVEKIT_KEY, LIVEKIT_SECRET, { identity: u.uid, name: u.name, ttl: '4h' });
    at.addGrant({
      roomJoin: true, room: meetingId,
      canSubscribe: true,
      canPublish: isHost,       // students: false = no camera, no mic, no screen share
      canPublishData: true,     // small messages only (raise hand)
      roomAdmin: isHost,
    });
    return Response.json({ url: LIVEKIT_URL, token: await at.toJwt() });
  } catch (e) { return fail(e); }
}
