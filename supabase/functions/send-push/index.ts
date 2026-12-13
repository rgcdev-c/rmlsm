// Sends a Web Push to every subscribed student of the given sections.
//
// Deploy:  supabase functions deploy send-push --project-ref budluwipjzeswwmsduet
// Secrets: supabase secrets set --project-ref budluwipjzeswwmsduet \
//            VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=...
//
// The private key lives here and never reaches a browser — the client only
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

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });

  try {
    const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer /i, '');
    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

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

    // Students of those sections: the legacy column plus the enrollment rows.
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
    const emails = [
      ...new Set(
        [...(direct ?? []), ...(viaEnrollment ?? [])]
          .map((s: { email?: string }) => (s.email ?? '').toLowerCase())
          .filter(Boolean),
      ),
    ];
    if (emails.length === 0) return json({ sent: 0, reason: 'no students' });

    const { data: subs } = await admin
      .from('push_subscriptions')
      .select('id, endpoint, p256dh, auth')
      .in('email', emails);
    if (!subs?.length) return json({ sent: 0, reason: 'no subscriptions' });

    webpush.setVapidDetails(
      'mailto:lms@ccs.edu.ph',
      Deno.env.get('VAPID_PUBLIC_KEY')!,
      Deno.env.get('VAPID_PRIVATE_KEY')!,
    );

    const payload = JSON.stringify({ title, body: body ?? '', url: './' });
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

    // Browsers drop subscriptions silently; pruning keeps later sends fast.
    if (dead.length) await admin.from('push_subscriptions').delete().in('id', dead);

    return json({ sent, failed: subs.length - sent });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
