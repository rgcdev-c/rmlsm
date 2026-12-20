/**
 * Cloudflare Pages Function: POST /api/grcexam/sync
 *
 * Receives exam/quiz scores pushed from GRCExam, upserts an activity under the
 * matching course/section, and upserts student grade_records matched by email.
 *
 * Required Cloudflare Pages Secrets:
 *   GRCEXAM_SYNC_TOKEN        shared secret matching GRCExam's LMS_SYNC_TOKEN
 *   SUPABASE_URL              e.g. https://xxxx.supabase.co
 *   SUPABASE_SERVICE_ROLE_KEY service role key (bypasses RLS for server sync)
 */

export async function onRequestPost({ request, env }) {
  const json = (body, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json' },
    });

  const expectedToken = env.GRCEXAM_SYNC_TOKEN || '';
  const authHeader = request.headers.get('Authorization') || '';
  if (!expectedToken || authHeader !== `Bearer ${expectedToken}`) {
    return json({ error: 'Unauthorized' }, 401);
  }

  const sbUrl = (env.SUPABASE_URL || '').replace(/\/+$/, '');
  const sbKey = env.SUPABASE_SERVICE_ROLE_KEY || '';
  if (!sbUrl || !sbKey) {
    return json({ error: 'SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY not configured' }, 500);
  }

  let payload;
  try {
    payload = await request.json();
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const examId = String(payload.exam_id || '').trim();
  const title = String(payload.title || '').trim();
  const sectionName = String(payload.section || '').trim();
  const totalPoints = Number(payload.total_points || 0);
  const category = payload.category === 'quiz' ? 'Quiz' : 'Exam';
  const scores = Array.isArray(payload.scores) ? payload.scores : [];

  if (!examId || !title || !sectionName) {
    return json({ error: 'Missing exam_id, title, or section' }, 400);
  }

  const sbFetch = async (path, options = {}) => {
    const res = await fetch(`${sbUrl}/rest/v1/${path}`, {
      ...options,
      headers: {
        apikey: sbKey,
        Authorization: `Bearer ${sbKey}`,
        'Content-Type': 'application/json',
        ...(options.headers || {}),
      },
    });
    const text = await res.text();
    if (!res.ok) {
      throw new Error(`Supabase ${res.status}: ${text}`);
    }
    return text ? JSON.parse(text) : null;
  };

  try {
    // 1. Find matching section (case-insensitive).
    const sections = await sbFetch(
      `sections?select=id,name&name=ilike.${encodeURIComponent(sectionName)}&limit=1`
    );
    if (!sections || sections.length === 0) {
      return json({ error: `Section "${sectionName}" not found in LMS` }, 404);
    }
    const sectionId = sections[0].id;

    // 2. Upsert the activity so re-syncing updates instead of duplicating.
    const activityId = `grcexam-${examId}-${sectionId}`;
    const today = new Date().toISOString().slice(0, 10);
    await sbFetch('activities?on_conflict=id', {
      method: 'POST',
      headers: { Prefer: 'resolution=merge-duplicates' },
      body: JSON.stringify({
        id: activityId,
        title,
        category_name: category,
        hps: totalPoints > 0 ? totalPoints : 100,
        date: today,
        period: 'midterm',
        section_id: sectionId,
        is_linked_to_gradebook: true,
        is_published: true,
        activity_type: category.toLowerCase(),
      }),
    });

    // 3. Match students by email first, then normalized name. Prefer students
    // whose section_id matches, but also check all students (in rm-lms, students
    // enrolled in multiple courses can have a different primary section_id).
    const normName = (n) =>
      String(n || '')
        .toLowerCase()
        .replace(/[^a-z0-9\s]/g, ' ')
        .split(/\s+/)
        .filter((w) => w.length > 1)
        .sort()
        .join(' ');

    const students = await sbFetch('students?select=student_id,email,name,section_id');
    const byEmail = new Map();
    const byName = new Map();
    // Load non-matching sections first so section-matching rows win on overwrite.
    const sorted = (students || []).sort((a, b) =>
      (a.section_id === sectionId ? 1 : 0) - (b.section_id === sectionId ? 1 : 0)
    );
    for (const s of sorted) {
      if (s.email) byEmail.set(s.email.trim().toLowerCase(), s.student_id);
      if (s.name) {
        const key = normName(s.name);
        if (key) byName.set(key, s.student_id);
      }
    }

    const records = [];
    let skipped = 0;
    for (const item of scores) {
      const email = String(item.email || '').trim().toLowerCase();
      const studentId = byEmail.get(email) || byName.get(normName(item.name));
      if (!studentId) {
        skipped++;
        continue;
      }
      records.push({
        student_id: studentId,
        activity_id: activityId,
        raw_score: Number(item.score || 0),
        remarks: 'Synced from GRCExam',
      });
    }

    // 4. Upsert grade_records.
    if (records.length > 0) {
      await sbFetch('grade_records?on_conflict=student_id,activity_id', {
        method: 'POST',
        headers: { Prefer: 'resolution=merge-duplicates' },
        body: JSON.stringify(records),
      });
    }

    return json({ ok: true, activity_id: activityId, synced: records.length, skipped });
  } catch (err) {
    return json({ error: err.message || 'Sync failed' }, 500);
  }
}
