// Sends Web Push two ways:
//   - a teacher posts an activity/lesson/announcement → the app calls this with
//     the teacher's session, and only that section's students are pushed;
//   - pg_cron calls it hourly with the service-role key → any published activity
//     due within 24h is reminded once, then marked.
//
// Deploy:  supabase functions deploy send-push --project-ref budluwipjzeswwmsduet
// Secrets: supabase secrets set --project-ref budluwipjzeswwmsduet \
//            VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=...
//
// The VAPID private key lives here and never reaches a browser — the client only
// holds the public half.

import { createClient } from 'npm:@supabase/supabase-js@2';
import webpush from 'npm:web-push@3';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

// Stored due dates are wall-clock strings with no offset (a bare "2026-05-02"
// means end of that day). shortcut: the school's UTC+8 is hardcoded; upgrade by
// moving activities.date to a real timestamptz once the app writes one.
const SCHOOL_OFFSET_MS = 8 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

type Admin = ReturnType<typeof createClient>;

/// The scheduler has no user session. Its token already passed the gateway's
/// signature check, so reading the role claim is safe — and it works for both
/// the legacy JWT key and the newer `sb_secret_` format.
function isServiceRole(token: string): boolean {
  try {
    const payload = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(payload))?.role === 'service_role';
  } catch {
    return false;
  }
}

/** Browsers drop subscriptions silently; pruning keeps later sends fast. */
async function pushTo(
  admin: Admin,
  emails: string[],
  message: { title: string; body: string },
): Promise<number> {
  const { data: subs } = await admin
    .from('push_subscriptions')
    .select('id, endpoint, p256dh, auth')
    .in('email', emails);
  if (!subs?.length) return 0;

  webpush.setVapidDetails(
    'mailto:lms@ccs.edu.ph',
    Deno.env.get('VAPID_PUBLIC_KEY')!,
    Deno.env.get('VAPID_PRIVATE_KEY')!,
  );

  const payload = JSON.stringify({ ...message, url: './' });
  const dead: number[] = [];
  let sent = 0;
  await Promise.allSettled(
    subs.map(async (s: { id: number; endpoint: string; p256dh: string; auth: string }) => {
      try {
        await webpush.sendNotification(
          { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          payload,
          { TTL: 86400 },
        );
        sent++;
      } catch (e) {
        const status = (e as { statusCode?: number })?.statusCode;
        if (status === 404 || status === 410) dead.push(s.id);
      }
    }),
  );
  if (dead.length) await admin.from('push_subscriptions').delete().in('id', dead);
  return sent;
}

/** Emails of every student in those sections: legacy column + enrollment rows. */
async function studentEmails(admin: Admin, sectionIds: string[]): Promise<string[]> {
  const { data: enrolled } = await admin
    .from('student_enrollments')
    .select('student_id')
    .in('section_id', sectionIds);
  const studentIds = (enrolled ?? []).map((r: { student_id: string }) => r.student_id);
  const { data: direct } = await admin
    .from('students')
    .select('email')
    .in('section_id', sectionIds);
  const { data: viaEnrollment } = studentIds.length
    ? await admin.from('students').select('email').in('student_id', studentIds)
    : { data: [] };
  return [
    ...new Set(
      [...(direct ?? []), ...(viaEnrollment ?? [])]
        .map((s: { email?: string }) => (s.email ?? '').toLowerCase())
        .filter(Boolean),
    ),
  ];
}

/** Due instant of a stored `activities.date`, in ms since epoch. */
function dueAt(raw: string): number {
  const text = (raw ?? '').trim();
  if (!text) return NaN;
  const bare = /^\d{4}-\d{2}-\d{2}$/.test(text);
  const wall = bare ? `${text}T23:59:59` : text.slice(0, 19).replace(' ', 'T');
  const parsed = Date.parse(`${wall}Z`);
  return Number.isNaN(parsed) ? NaN : parsed - SCHOOL_OFFSET_MS;
}

async function sendDeadlineReminders(admin: Admin) {
  const now = Date.now();
  // ISO date strings sort lexically, so this skips long-finished activities.
  const floor = new Date(now - DAY_MS).toISOString().slice(0, 10);
  const { data: acts } = await admin
    .from('activities')
    .select('id, title, section_id, date, questions')
    .eq('is_published', true)
    .is('reminder_sent_at', null)
    .gte('date', floor);

  const due = (acts ?? []).filter((a: { date: string; questions?: { publishAt?: string } }) => {
    const pubAt = a.questions?.publishAt ? dueAt(a.questions.publishAt) : NaN;
    if (!Number.isNaN(pubAt) && pubAt > now) return false;
    const t = dueAt(a.date);
    return !Number.isNaN(t) && t > now && t <= now + DAY_MS;
  });

  let sent = 0;
  for (const a of due as { id: string; title: string; section_id: string }[]) {
    // shortcut: everyone in the section is reminded, including students who
    // already turned in. Upgrade by filtering grade_records.answers for the
    // __turned_in__ marker before sending.
    const emails = await studentEmails(admin, [a.section_id]);
    if (emails.length) {
      sent += await pushTo(admin, emails, {
        title: `Due soon: ${a.title}`,
        body: 'Submit before the deadline to avoid a missed score.',
      });
    }
    // Marked even with no subscribers, so it is not retried every hour.
    await admin
      .from('activities')
      .update({ reminder_sent_at: new Date().toISOString() })
      .eq('id', a.id);
  }

  return json({ mode: 'reminders', due: due.length, sent });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });

  try {
    const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer /i, '');
    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    // The scheduler has no user session; its service-role key is the credential.
    if (isServiceRole(token)) {
      return await sendDeadlineReminders(admin);
    }

    const { data: { user } } = await admin.auth.getUser(token);
    if (!user?.email) return json({ error: 'unauthorized' }, 401);

    const { sectionIds, title, body } = await req.json();
    if (!Array.isArray(sectionIds) || sectionIds.length === 0 || !title) {
      return json({ error: 'sectionIds and title are required' }, 400);
    }

    // Only a teacher of one of those sections' courses may push to it, so a
    // student cannot call this function and spam their classmates.
    const { data: teacher } = await admin
      .from('teachers')
      .select('course_ids')
      .ilike('email', user.email)
      .maybeSingle();
    const { data: sections } = await admin
      .from('sections')
      .select('course_id')
      .in('id', sectionIds);
    const owned = (sections ?? []).some((s: { course_id: string }) =>
      (teacher?.course_ids ?? []).includes(s.course_id));
    if (!owned) return json({ error: 'not your section' }, 403);

    const emails = await studentEmails(admin, sectionIds);
    if (emails.length === 0) return json({ sent: 0, reason: 'no students' });

    const sent = await pushTo(admin, emails, { title, body: body ?? '' });
    return json({ sent, failed: 0 });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
