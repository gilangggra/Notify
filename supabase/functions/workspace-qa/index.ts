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

Deno.serve(async (req) => {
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

    const body = await req.json();
    const mode = body.mode ?? 'ask';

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
      const rows = [];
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
          .upsert(rows, { onConflict: 'page_id,chunk_index' });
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

    const queryEmbedding = await embedText(question, geminiKey);
    const { data: matches, error: matchErr } = await supabase.rpc(
      'match_workspace_pages',
      {
        p_workspace_id: workspaceId,
        p_query_embedding: `[${queryEmbedding.join(',')}]`,
        p_match_count: 5,
      },
    );
    if (matchErr) throw matchErr;

    const sources = (matches ?? []).map((m: Record<string, unknown>) => ({
      page_id: m.page_id,
      page_title: m.page_title,
      excerpt: String(m.content_text ?? '').slice(0, 180),
      similarity: m.similarity,
    }));

    const contextBlock = (matches ?? [])
      .map(
        (m: Record<string, unknown>, idx: number) =>
          `[${idx + 1}] Halaman "${m.page_title}":\n${m.content_text}`,
      )
      .join('\n\n---\n\n');

    const prompt = contextBlock
      ? `Jawab pertanyaan pengguna secara akurat hanya berdasarkan catatan workspace berikut. Sebutkan judul halaman sumbernya jika relevan.\n\nKonteks Workspace:\n${contextBlock}\n\nPertanyaan: ${question}`
      : `Tidak ditemukan catatan yang cocok di indeks workspace untuk pertanyaan: "${question}". Jawab dengan jujur bahwa belum ada catatan relevan yang terindeks.`;

    const geminiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(geminiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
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
