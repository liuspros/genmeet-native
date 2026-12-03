// Shared helpers for the live class routes. Drop into your Next.js server (same project as /api/meetings).
// ADAPT: if you already have a firebase-admin init and a "verify bearer token" helper, import those
// and delete the two helpers marked below.
import { getApps, initializeApp, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

// ---- ADAPT 1: admin init (skip if you already export `adminDb` somewhere) ----
if (!getApps().length) {
  initializeApp({ credential: cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT!)) });
}
export const db = getFirestore();

// ---- ADAPT 2: who is calling (same Firebase ID token the app already sends) ----
export async function userFrom(req: Request) {
  const h = req.headers.get('authorization') || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : '';
  if (!token) throw new HttpError(401, 'Sign in again.');
  const decoded = await getAuth().verifyIdToken(token);
  const snap = await db.doc(`users/${decoded.uid}`).get();
  if (!snap.exists) throw new HttpError(403, 'No profile for this account.');
  const p = snap.data()!;
  return { uid: decoded.uid, name: (p.name as string) || 'User', role: p.role as string, courses: (p.courses as string[]) || [] };
}

export class HttpError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

export function fail(e: unknown) {
  if (e instanceof HttpError) return Response.json({ error: e.message }, { status: e.status });
  console.error(e);
  return Response.json({ error: 'Server error.' }, { status: 500 });
}

export const LIVEKIT_URL = process.env.LIVEKIT_URL!; // wss://your-project.livekit.cloud
export const LIVEKIT_KEY = process.env.LIVEKIT_API_KEY!;
export const LIVEKIT_SECRET = process.env.LIVEKIT_API_SECRET!;

// ---- ADAPT 3: ring every student of the course. ----
// Best: call the same function your existing /api/meetings route uses for the "class starting" push,
// with these data fields. This fallback assumes each student's phone tokens are in users/{uid}.fcmTokens (array).
// Change the field name if /api/push/register stores tokens somewhere else.
export async function ringCourse(opts: { course: string; title: string; meetingId: string; hostUid: string; lecturerName: string }) {
  const students = await db.collection('users').where('courses', 'array-contains', opts.course).get();
  const tokens: string[] = [];
  students.forEach((d) => {
    if (d.id === opts.hostUid) return;
    const t = d.data().fcmTokens;
    if (Array.isArray(t)) tokens.push(...t);
  });
  for (let i = 0; i < tokens.length; i += 500) {
    await getMessaging().sendEachForMulticast({
      tokens: tokens.slice(i, i + 500),
      // Data-only + high priority so the app can show the full-screen ringing alert even when closed.
      data: { kind: 'class-start', title: `${opts.lecturerName} is live`, body: opts.title, course: opts.course, link: '', meetingId: opts.meetingId, mode: 'live' },
      android: { priority: 'high', ttl: 60_000 },
    });
  }
  return tokens.length;
}
