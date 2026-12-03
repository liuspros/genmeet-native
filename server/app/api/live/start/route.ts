import { db, userFrom, fail, HttpError, ringCourse } from '@/lib/live';

// Lecturer taps "Start class now": create the class record and ring every student.
export async function POST(req: Request) {
  try {
    const u = await userFrom(req);
    if (u.role !== 'lecturer') throw new HttpError(403, 'Only lecturers can start a class.');
    const { course, title } = await req.json();
    if (!course || !u.courses.includes(course)) throw new HttpError(403, 'You do not teach this course.');
    const now = Date.now();
    const ref = db.collection('meetings').doc(); // the document id is also the LiveKit room name
    await ref.set({
      classCode: course, title: String(title || course).slice(0, 120),
      start: now, end: now + 3 * 60 * 60 * 1000, // the lecturer ends it earlier with "End class"
      link: '', mode: 'live', status: 'live',
      lecturerName: u.name, hostUid: u.uid, createdAt: now,
    });
    const rung = await ringCourse({ course, title: String(title || course), meetingId: ref.id, hostUid: u.uid, lecturerName: u.name });
    return Response.json({ meetingId: ref.id, rung });
  } catch (e) { return fail(e); }
}
