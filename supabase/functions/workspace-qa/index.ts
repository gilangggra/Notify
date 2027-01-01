// Supabase Edge Function: workspace-qa (RAG pgvector + Gemini Embeddings untuk Notify)
// Deploy:
//   supabase secrets set GEMINI_API_KEY=your_key_here
//   supabase functions deploy workspace-qa

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};

const MONTHS_ID = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

function formatReadableDate(value: unknown): string {
  if (value === null || value === undefined) return 'Belum dijadwalkan';
  const raw = String(value).trim();
  if (!raw) return 'Belum dijadwalkan';
  const parsed = new Date(raw);
  if (Number.isNaN(parsed.getTime())) return raw;
  const day = parsed.getUTCDate();
  const month = MONTHS_ID[parsed.getUTCMonth()] ?? '';
  const year = parsed.getUTCFullYear();
  return `${day} ${month} ${year}`;
}

function formatStatusLabel(value: unknown): string {
  const key = String(value ?? '')
    .trim()
    .toLowerCase();
  switch (key) {
    case 'todo':
    case 'to_do':
    case 'to-do':
      return 'To-do';
    case 'in_progress':
    case 'inprogress':
    case 'in-progress':
      return 'In Progress';
    case 'review':
    case 'in_review':
    case 'in-review':
      return 'In Review';
    case 'done':
    case 'completed':
      return 'Selesai';
    case 'on_hold':
    case 'paused':
      return 'Tertunda';
    default:
      return key ? key.replace(/[_-]+/g, ' ') : 'To-do';
  }
}

function formatPriorityLabel(value: unknown): string {
  const key = String(value ?? '')
    .trim()
    .toLowerCase();
  switch (key) {
    case 'urgent':
      return 'Urgent';
    case 'high':
      return 'Tinggi';
    case 'medium':
      return 'Menengah';
    case 'normal':
    case 'low':
      return 'Normal';
    default:
      return key ? key.replace(/[_-]+/g, ' ') : 'Normal';
  }
}

function formatJsonList(value: unknown): string {
  if (value === null || value === undefined) return '';
  let items: unknown[] = [];
  if (Array.isArray(value)) {
    items = value;
  } else if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed || trimmed === '[]' || trimmed === 'null') return '';
    try {
      const parsed = JSON.parse(trimmed);
      if (Array.isArray(parsed)) {
        items = parsed;
      } else {
        return trimmed;
      }
    } catch {
      return trimmed;
    }
  }
  const labels = items
    .map((item) => {
      if (typeof item === 'string') return item.trim();
      if (item && typeof item === 'object') {
        const obj = item as Record<string, unknown>;
        return String(obj.name ?? obj.label ?? obj.email ?? '').trim();
      }
      return '';
    })
    .filter((label) => label.length > 0);
  return labels.join(', ');
}

const WORKSPACE_QA_SYSTEM_INSTRUCTION = [
  'Anda adalah Notify AI, asisten produktivitas profesional untuk workspace Notify.',
  'Gaya komunikasi: bahasa Indonesia yang ringkas, sopan, terstruktur, dan langsung ke inti tanpa basa-basi pembuka/penutup seperti "Tentu, berikut..." atau "Semoga membantu".',
  'Format jawaban menggunakan Markdown bersih agar mudah dipindai:',
  '- Awali dengan ringkasan langsung 1-2 kalimat yang menjawab pertanyaan inti.',
  '- Gunakan heading singkat (###) hanya bila ada lebih dari satu kelompok informasi.',
  '- Gunakan bullet (-) dengan label **tebal** untuk daftar proyek, tugas, atau jadwal rapat.',
  '- Gunakan daftar bernomor (1., 2., 3.) bila menyarankan langkah tindak lanjut.',
  'Aturan ketat:',
  '- DILARANG menampilkan kode internal atau format mentah seperti JSON array (["..."]), status snake_case (in_progress), timestamp ISO (2026-05-01T00:00:00Z), atau tag referensi teknis ([S1], [P1], task:id).',
  '- Sebutkan nama proyek, tugas, rapat, atau halaman secara alami.',
  '- Jawab hanya berdasarkan konteks workspace yang tersedia; jika tidak ada data yang cocok, sampaikan dengan jujur dan singkat.',
].join('\n');

function chunkText(text: string, maxChars = 1200): string[] {
  const clean = text.trim();
  if (!clean) return [];
  const chunks: string[] = [];
  for (let i = 0; i < clean.length; i += maxChars) {
    chunks.push(clean.slice(i, i + maxChars));
  }
  return chunks;
}

async function embedText(text: string, geminiKey: string): Promise<number[]> {
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/text-embedding-004:embedContent?key=${encodeURIComponent(geminiKey)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        content: { parts: [{ text }] },
        outputDimensionality: 768,
      }),
    },
  );
  const raw = await res.text();
  let json: Record<string, unknown> | null = null;
  try {
    json = raw ? JSON.parse(raw) : null;
  } catch {
    json = null;
  }
  if (!res.ok) {
    const errObj = json?.error as { message?: string } | undefined;
    throw new Error(errObj?.message ?? `Gemini embedding failed (${res.status})`);
  }
  const embedding = json?.embedding as { values?: number[] } | undefined;
  return embedding?.values ?? [];
}

interface EmbeddingRow {
  workspace_id: string;
  page_id: string;
  chunk_index: number;
  content_text: string;
  embedding: string;
  updated_at: string;
}

interface SynchroProjectRow {
  id: string;
  title: string;
  description?: string | null;
  status?: string | null;
  priority?: string | null;
  progress?: number | null;
  due_date?: string | null;
  tags_json?: unknown;
}

interface SynchroTaskRow {
  id: string;
  title: string;
  description?: string | null;
  status?: string | null;
  priority?: string | null;
  progress?: number | null;
  due_date?: string | null;
  time_slot?: string | null;
  tags_json?: unknown;
  assignees_json?: unknown;
}

interface SynchroMeetingRow {
  id: string;
  title: string;
  meeting_date?: string | null;
  time_range?: string | null;
  participants_json?: unknown;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser();
    if (authError || !user) {
      return new Response(JSON.stringify({ error: 'Invalid session' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const geminiKey = Deno.env.get('GEMINI_API_KEY');
    if (!geminiKey) {
      return new Response(
        JSON.stringify({ error: 'GEMINI_API_KEY belum diset di Supabase Secrets' }),
        {
          status: 500,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        },
      );
    }

    const body = (await req.json()) as Record<string, unknown>;
    const mode = String(body.mode ?? 'ask');

    if (mode === 'index_page') {
      const workspaceId = String(body.workspace_id ?? '');
      const pageId = String(body.page_id ?? '');
      const title = String(body.title ?? '');
      const contentText = String(body.content_text ?? '');
      if (!workspaceId || !pageId) {
        return new Response(JSON.stringify({ error: 'workspace_id & page_id wajib diisi' }), {
          status: 400,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }

      // Pastikan halaman memang milik workspace ini (mencegah cross-workspace injection).
      const { data: pageRow, error: pageErr } = await supabase
        .from('pages')
        .select('id')
        .eq('id', pageId)
        .eq('workspace_id', workspaceId)
        .maybeSingle();
      if (pageErr) throw pageErr;
      if (!pageRow) {
        return new Response(
          JSON.stringify({ error: 'Halaman tidak ditemukan di workspace ini' }),
          {
            status: 404,
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
          },
        );
      }

      // Hitung seluruh embedding terlebih dahulu sebelum memodifikasi tabel
      // agar kegagalan Gemini di tengah proses tidak menghapus indeks lama.
      const fullText = `${title}\n\n${contentText}`.trim();
      const chunks = chunkText(fullText);
      const rows: EmbeddingRow[] = [];
      for (let i = 0; i < chunks.length; i++) {
        const vector = await embedText(chunks[i], geminiKey);
        rows.push({
          workspace_id: workspaceId,
          page_id: pageId,
          chunk_index: i,
          content_text: chunks[i],
          embedding: `[${vector.join(',')}]`,
          updated_at: new Date().toISOString(),
        });
      }
      if (rows.length > 0) {
        const { error: upsertErr } = await supabase
          .from('page_embeddings')
          .upsert(rows as unknown as Array<Record<string, unknown>>, {
            onConflict: 'page_id,chunk_index',
          });
        if (upsertErr) throw upsertErr;
      }

      // Hapus sisa chunk lama yang indeksnya sudah melebihi jumlah chunk baru.
      const { error: cleanupErr } = await supabase
        .from('page_embeddings')
        .delete()
        .eq('page_id', pageId)
        .gte('chunk_index', rows.length);
      if (cleanupErr) throw cleanupErr;

      return new Response(JSON.stringify({ indexed_chunks: rows.length }), {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const workspaceId = String(body.workspace_id ?? '');
    const question = String(body.question ?? '').trim();
    if (!workspaceId || !question) {
      return new Response(
        JSON.stringify({ error: 'workspace_id dan question wajib diisi' }),
        {
          status: 400,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        },
      );
    }

    // 1. Ambil konteks langsung dari tabel Synchro (RLS sesuai sesi user)
    const [projRes, taskRes, meetRes] = await Promise.all([
      supabase
        .from('synchro_projects')
        .select('id, title, description, status, priority, progress, due_date, tags_json')
        .eq('workspace_id', workspaceId)
        .limit(30),
      supabase
        .from('synchro_tasks')
        .select('id, title, description, status, priority, progress, due_date, time_slot, tags_json, assignees_json')
        .eq('workspace_id', workspaceId)
        .limit(60),
      supabase
        .from('synchro_meetings')
        .select('id, title, meeting_date, time_range, participants_json')
        .eq('workspace_id', workspaceId)
        .limit(30),
    ]);

    const synchroDocs: Array<{
      page_id: string;
      page_title: string;
      content_text: string;
    }> = [];

    const projects = (projRes.data ?? []) as unknown as SynchroProjectRow[];
    const tasks = (taskRes.data ?? []) as unknown as SynchroTaskRow[];
    const meetings = (meetRes.data ?? []) as unknown as SynchroMeetingRow[];

    for (const p of projects) {
      const details = [
        `Status: ${formatStatusLabel(p.status)}`,
        `Prioritas: ${formatPriorityLabel(p.priority)}`,
        `Progress: ${p.progress ?? 0}%`,
        `Deadline: ${formatReadableDate(p.due_date)}`,
      ];
      const tags = formatJsonList(p.tags_json);
      if (tags) details.push(`Tag: ${tags}`);
      const desc = String(p.description ?? '').trim();
      if (desc) details.push(`Deskripsi: ${desc}`);
      synchroDocs.push({
        page_id: `project:${p.id}`,
        page_title: `Proyek: ${p.title}`,
        content_text: `${details.join(' · ')}.`,
      });
    }
    for (const t of tasks) {
      const deadlineText = t.time_slot
        ? `${formatReadableDate(t.due_date)} (${t.time_slot})`
        : formatReadableDate(t.due_date);
      const details = [
        `Status: ${formatStatusLabel(t.status)}`,
        `Prioritas: ${formatPriorityLabel(t.priority)}`,
        `Progress: ${t.progress ?? 0}%`,
        `Deadline: ${deadlineText}`,
      ];
      const assignees = formatJsonList(t.assignees_json);
      if (assignees) details.push(`Penanggung jawab: ${assignees}`);
      const tags = formatJsonList(t.tags_json);
      if (tags) details.push(`Tag: ${tags}`);
      const desc = String(t.description ?? '').trim();
      if (desc) details.push(`Deskripsi: ${desc}`);
      synchroDocs.push({
        page_id: `task:${t.id}`,
        page_title: `Task: ${t.title}`,
        content_text: `${details.join(' · ')}.`,
      });
    }
    for (const m of meetings) {
      const details = [
        `Tanggal: ${formatReadableDate(m.meeting_date)}${m.time_range ? ` (${m.time_range})` : ''}`,
      ];
      const participants = formatJsonList(m.participants_json);
      if (participants) details.push(`Peserta: ${participants}`);
      synchroDocs.push({
        page_id: `meeting:${m.id}`,
        page_title: `Meeting: ${m.title}`,
        content_text: `${details.join(' · ')}.`,
      });
    }

    // 2. Best-effort vector search pada tabel `page_embeddings` (jika sudah dimigrasi)
    let pageMatches: Array<Record<string, unknown>> = [];
    try {
      const queryEmbedding = await embedText(question, geminiKey);
      if (queryEmbedding.length > 0) {
        const { data: matches } = await supabase.rpc('match_workspace_pages', {
          p_workspace_id: workspaceId,
          p_query_embedding: `[${queryEmbedding.join(',')}]`,
          p_match_count: 4,
        });
        pageMatches = (matches ?? []) as Array<Record<string, unknown>>;
      }
    } catch {
      pageMatches = [];
    }

    // 3. Ranking keyword ringan untuk memilih dokumen Synchro paling relevan
    const qLower = question.toLowerCase();
    const terms = qLower
      .split(/[^a-z0-9\u00C0-\u024F]+/)
      .filter((t) => t.length >= 2);
    const rankedSynchro = synchroDocs
      .map((doc) => {
        const tLower = doc.page_title.toLowerCase();
        const cLower = doc.content_text.toLowerCase();
        let score = 0;
        for (const term of terms) {
          if (tLower.includes(term)) score += 3;
          if (cLower.includes(term)) score += 1;
        }
        return { doc, score };
      })
      .sort((a, b) => b.score - a.score);

    const pickedSynchro = rankedSynchro
      .slice(0, 12)
      .map((entry) => entry.doc);

    const sources = [
      ...pickedSynchro.slice(0, 5).map((d) => ({
        page_id: d.page_id,
        page_title: d.page_title,
        excerpt: d.content_text.slice(0, 180),
        similarity: null,
      })),
      ...pageMatches.map((m) => ({
        page_id: m.page_id,
        page_title: m.page_title,
        excerpt: String(m.content_text ?? '').slice(0, 180),
        similarity: m.similarity,
      })),
    ];

    const contextSections = [
      ...pickedSynchro.map((d) => `${d.page_title}\n${d.content_text}`),
      ...pageMatches.map(
        (m) => `Halaman "${m.page_title}"\n${m.content_text}`,
      ),
    ];
    const contextBlock = contextSections.join('\n\n---\n\n');

    const prompt = contextBlock
      ? `Konteks Workspace:\n${contextBlock}\n\nPertanyaan Pengguna:\n${question}`
      : `Workspace ini belum memiliki proyek, tugas, rapat, atau catatan yang tersimpan.\n\nPertanyaan Pengguna:\n${question}\n\nJelaskan dengan singkat, sopan, dan jujur bahwa data belum tersedia, lalu beri 1 saran langkah praktis.`;

    const geminiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(geminiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: {
            parts: [{ text: WORKSPACE_QA_SYSTEM_INSTRUCTION }],
          },
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
        }),
      },
    );

    const rawGemini = await geminiRes.text();
    let geminiJson: Record<string, unknown> | null = null;
    try {
      geminiJson = rawGemini ? JSON.parse(rawGemini) : null;
    } catch {
      geminiJson = null;
    }
    if (!geminiRes.ok) {
      const errObj = geminiJson?.error as { message?: string } | undefined;
      throw new Error(errObj?.message ?? `Gemini API error (${geminiRes.status})`);
    }

    const candidates = (geminiJson?.candidates ?? []) as Array<{
      content?: { parts?: Array<{ text?: string }> };
    }>;
    const parts = candidates[0]?.content?.parts ?? [];
    const answer = parts
      .map((p: { text?: string }) => p.text ?? '')
      .join('')
      .trim();

    return new Response(JSON.stringify({ answer, sources }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
