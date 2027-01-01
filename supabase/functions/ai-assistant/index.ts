// Supabase Edge Function: ai-assistant (Gemini API Proxy untuk Notify)
// Deploy:
//   supabase secrets set GEMINI_API_KEY=your_key_here
//   supabase functions deploy ai-assistant

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};

type AiAction =
  | 'summarize'
  | 'rewrite'
  | 'continue_writing'
  | 'checklist'
  | 'translate'
  | 'custom';

const VALID_ACTIONS = new Set<AiAction>([
  'summarize',
  'rewrite',
  'continue_writing',
  'checklist',
  'translate',
  'custom',
]);

const AI_ASSISTANT_SYSTEM_INSTRUCTION = [
  'Anda adalah Notify AI, asisten penulisan dan produktivitas profesional.',
  'Aturan format jawaban:',
  '- Langsung berikan hasil inti tanpa kalimat pembuka/penutup basa-basi seperti "Tentu, berikut hasilnya" atau "Semoga membantu".',
  '- Gunakan struktur Markdown yang rapi, ringkas, dan mudah dipindai (heading ### bila perlu, bullet -, **tebal** untuk poin kunci, checklist - [ ] untuk daftar tugas).',
  '- Pertahankan nada profesional, jelas, dan alami sesuai bahasa konteks atau permintaan pengguna.',
  '- Jika instruksi pengguna meminta format ketat tertentu (misalnya hanya daftar bernomor), ikuti format tersebut secara persis.',
].join('\n');

function buildPrompt(params: {
  action: AiAction;
  contextText: string;
  customPrompt?: string;
  targetLanguage?: string;
}): string {
  const { action, contextText, customPrompt, targetLanguage } = params;
  const body = contextText.trim();

  switch (action) {
    case 'summarize':
      return [
        'Ringkas catatan berikut secara profesional dan mudah dipindai (gunakan bahasa yang sama dengan catatan):',
        '- Mulai dengan 1 kalimat ringkasan inti.',
        '- Lanjutkan dengan bagian "### Poin Utama" berisi 3-6 bullet dengan **kata kunci tebal**.',
        '- Jika ada keputusan atau tindak lanjut penting, tambahkan bagian "### Tindak Lanjut".',
        '',
        body,
      ].join('\n');
    case 'rewrite':
      return `Perbaiki tata bahasa, alur, dan kejelasan tulisan berikut agar terdengar lebih profesional dan enak dibaca tanpa mengubah maksud aslinya. Kembalikan langsung versi hasil perbaikan dalam Markdown bersih:\n\n${body}`;
    case 'continue_writing':
      return `Lanjutkan tulisan berikut secara alami, koheren, dan relevan (2-4 paragraf atau poin yang sesuai nada tulisan). Kembalikan hanya bagian lanjutannya dalam Markdown bersih:\n\n${body}`;
    case 'checklist':
      return `Ekstrak seluruh action items konkret dari catatan berikut menjadi daftar checklist Markdown (- [ ] ...) yang singkat, diawali kata kerja aktif, dan langsung bisa dikerjakan:\n\n${body}`;
    case 'translate': {
      const lang = (targetLanguage ?? 'Inggris').trim() || 'Inggris';
      return `Terjemahkan catatan berikut ke bahasa ${lang} secara alami dan profesional dengan tetap mempertahankan struktur Markdown:\n\n${body}`;
    }
    case 'custom': {
      const prompt = (customPrompt ?? '').trim();
      return body.length > 0
        ? `Instruksi pengguna:\n${prompt}\n\nKonteks:\n${body}`
        : prompt;
    }
  }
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

    const payload = (await req.json()) as Record<string, unknown>;
    const rawAction = String(payload.action ?? 'custom');
    if (!VALID_ACTIONS.has(rawAction as AiAction)) {
      return new Response(
        JSON.stringify({ error: `Action tidak didukung: ${rawAction}` }),
        {
          status: 400,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        },
      );
    }
    const prompt = buildPrompt({
      action: rawAction as AiAction,
      contextText: String(payload.context_text ?? ''),
      customPrompt:
        typeof payload.custom_prompt === 'string'
          ? payload.custom_prompt
          : undefined,
      targetLanguage:
        typeof payload.target_language === 'string'
          ? payload.target_language
          : undefined,
    });

    if (!prompt || !prompt.trim()) {
      return new Response(JSON.stringify({ error: 'Prompt tidak boleh kosong' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const geminiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(geminiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: {
            parts: [{ text: AI_ASSISTANT_SYSTEM_INSTRUCTION }],
          },
          contents: [{ role: 'user', parts: [{ text: prompt }] }],
        }),
      },
    );

    const rawBody = await geminiRes.text();
    let geminiJson: Record<string, unknown> | null = null;
    try {
      geminiJson = rawBody ? JSON.parse(rawBody) : null;
    } catch {
      geminiJson = null;
    }
    if (!geminiRes.ok) {
      const errObj = geminiJson?.error as { message?: string } | undefined;
      const msg = errObj?.message ?? `Gemini API error (${geminiRes.status})`;
      return new Response(JSON.stringify({ error: msg }), {
        status: geminiRes.status,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const candidates = (geminiJson?.candidates ?? []) as Array<{
      content?: { parts?: Array<{ text?: string }> };
    }>;
    const parts = candidates[0]?.content?.parts ?? [];
    const text = parts
      .map((p: { text?: string }) => p.text ?? '')
      .join('')
      .trim();

    return new Response(JSON.stringify({ text }), {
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
