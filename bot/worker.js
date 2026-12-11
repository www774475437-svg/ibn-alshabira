// The search bot of sheikh Qaid bin Ghanim al-Shabira's recordings and answers (Telegram).
// A person writes what he looks for; the bot answers with buttons: the
// recording, its written-out text, both, or the words said at that minute.
// Data: the D1 database filled by tool/bot_index.py.

const SPAN = 2000;
const STOP = new Set(('في من على عن الى إلى ما هل هو هي هذا هذه ذلك التي الذي ان أن إن او أو ثم مع كل قد لا لم لن يا ' +
  'اريد أريد ابغى أبغى ابحث أبحث اعطني أعطني هات ارسل أرسل لي كلام شيخ شيخنا صوتيه مقاله تفريغ ' +
  'حول بخصوص موضوع قال قول ماذا كيف متى اين حكم رد ردود قايد شابره غانم').split(' ').map(w => norm(w)).filter(Boolean));

function norm(text) {
  let t = (text || '').toLowerCase()
    .replace(/[ؐ-ًؚ-ٰٟۖ-ۭـ]/g, '')
    .replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 0x660))
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ي').replace(/ة/g, 'ه')
    .replace(/ؤ/g, 'و').replace(/ئ/g, 'ي')
    .replace(/[^0-9a-zء-ي]+/g, ' ').trim();
  return t.split(' ').filter(Boolean)
    .map(w => w.replace(/^(?:[وفبكل]?ال|لل)(?=.{3})/, '')).join(' ');
}

const clock = s => {
  s = Math.max(0, s | 0);
  const h = (s / 3600) | 0, m = ((s % 3600) / 60) | 0, x = s % 60;
  const p = n => String(n).padStart(2, '0');
  return h ? `${h}:${p(m)}:${p(x)}` : `${p(m)}:${p(x)}`;
};
const cut = (t, n) => (t.length > n ? t.slice(0, n - 1).trimEnd() + '…' : t);
const bare = t => t.replace(/[\u064b-\u065f\u0670\u0640]/g, '');
const ICON = { a: '🎧', p: '📝', s: '📝', k: '📘' };

async function tg(env, method, body) {
  const r = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/${method}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  const j = await r.json().catch(() => ({}));
  if (!j.ok) console.log('telegram', method, j.description);
  return j.ok ? j.result : null;
}
const say = (env, chat, text, keyboard) => tg(env, 'sendMessage', {
  chat_id: chat, text, disable_web_page_preview: true,
  ...(keyboard ? { reply_markup: { inline_keyboard: keyboard } } : {}),
});

// ---- search ---------------------------------------------------------------

function matches(tokens) {
  const qs = [];
  const quoted = tokens.map(t => `"${t}"`);
  const wide = tokens.map(t => (t.length >= 4 ? `"${t}"*` : `"${t}"`));
  if (tokens.length > 1) qs.push(`"${tokens.join(' ')}"`);
  qs.push(quoted.join(' AND '));
  if (wide.join() !== quoted.join()) qs.push(wide.join(' AND '));
  if (tokens.length > 2) qs.push(`NEAR(${quoted.join(' ')}, 30)`);
  if (tokens.length > 1) qs.push(wide.join(' OR '));
  return [...new Set(qs)];
}

// The model that words things: Gemini when its key is added, otherwise the
// model that runs on Cloudflare itself (no key needed).
function textOf(r) {
  if (!r) return '';
  if (typeof r === 'string') return r;
  if (typeof r.response === 'string' && r.response) return r.response;
  if (r.output_text) return r.output_text;
  const c = r.choices && r.choices[0] && r.choices[0].message && r.choices[0].message.content;
  if (c) return typeof c === 'string' ? c : JSON.stringify(c);
  if (Array.isArray(r.output)) {
    return r.output.filter(o => o.type === 'message')
      .flatMap(o => o.content || []).map(x => x.text || '').join('').trim();
  }
  return '';
}

async function llm(env, prompt, max = 700) {
  env.aiDown = false;
  try {
    if (env.GEMINI_KEY) {
      // Tried in order, so it keeps working when a model is retired; after its daily
      // free limit the Cloudflare models below take over.
      for (const model of [env.GEMINI_MODEL || 'gemini-3.5-flash', 'gemini-2.5-flash', 'gemini-3.5-flash-lite', 'gemini-2.5-flash-lite']) {
        try {
          const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
            method: 'POST',
            headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY },
            signal: AbortSignal.timeout(25000),
            body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], generationConfig: { temperature: 0.2 } }),
          });
          const j = await r.json();
          const t = j.candidates && j.candidates[0] && j.candidates[0].content &&
            (j.candidates[0].content.parts || []).map(x => x.text || '').join('');
          if (t) return t;
          console.log('gemini', model, JSON.stringify(j).slice(0, 300));
        } catch (e) {
          console.log('gemini', model, String(e));
        }
      }
    }
    if (env.AI) {
      // The strongest model on Cloudflare first, then the older one if it fails.
      for (const model of [env.AI_MODEL || '@cf/openai/gpt-oss-120b', '@cf/meta/llama-3.3-70b-instruct-fp8-fast']) {
        try {
          const big = model.includes('gpt-oss');
          const r = await env.AI.run(model, big
            ? { input: prompt, reasoning: { effort: 'medium' }, max_output_tokens: max + 1500 }
            : { messages: [{ role: 'user', content: prompt }], max_tokens: max, temperature: 0.2 });
          const t = textOf(r);
          if (t) return t;
          console.log('ai empty', model, JSON.stringify(r).slice(0, 300));
        } catch (e) {
          console.log('ai', model, String(e));
        }
      }
    }
  } catch (e) {
    console.log('llm', String(e));
  }
  env.aiDown = true;
  return '';
}

async function ask(env, text) {
  // The question is also turned into other short wordings.
  if (!env.GEMINI_KEY && !env.AI) return [];
  const t = await llm(env,
    'شخص يبحث في دروس وأجوبة ومقالات شيخ سلفي يمني.'+'  حوّل طلبه إلى عبارات بحث قصيرة (كلمتان إلى أربع) ' +
    'يُحتمل أن ترد بلفظها في كلام الشيخ، بمرادفات وصيغ مختلفة. أعد مصفوفة JSON فيها أربع عبارات على الأكثر ولا شيء غيرها.\n' +
    'الطلب: ' + text, 200);
  try {
    const m = t.match(/\[[\s\S]*\]/);
    const out = JSON.parse(m ? m[0] : t);
    return Array.isArray(out) ? out.filter(x => typeof x === 'string').slice(0, 4) : [];
  } catch (e) {
    return [];
  }
}

function tokensOf(text) {
  const all = norm(text).split(' ').filter(w => w.length > 1);
  const kept = all.filter(w => !STOP.has(w));
  return (kept.length ? kept : all).slice(0, 8);
}

async function search(env, text, limit = 8) {
  const found = new Map(); // item n -> {n, at, id}
  const run = async tokens => {
    for (const m of matches(tokens)) {
      if (found.size >= limit) return;
      let rows = [];
      try {
        rows = (await env.DB.prepare(
          'SELECT ft.rowid AS id, c.item AS n, c.at AS at FROM ft JOIN chunk c ON c.id = ft.rowid ' +
          'WHERE ft MATCH ?1 ORDER BY bm25(ft, 12.0, 1.0) LIMIT 80').bind(m).all()).results;
      } catch (e) { console.log('match', m, String(e)); }
      for (const r of rows) {
        const old = found.get(r.n);
        if (!old) { if (found.size < limit) found.set(r.n, { ...r }); }
        // The title matched first: still remember where the words are said.
        else if (old.at < 0 && r.at >= 0 && old.q === undefined) { old.at = r.at; old.id = r.id; old.q = 1; }
      }
    }
  };
  const tokens = tokensOf(text);
  if (!tokens.length) return [];
  await run(tokens);
  if (found.size < limit) {
    for (const other of await ask(env, text)) {
      const t = tokensOf(other);
      if (t.length && t.join(' ') !== tokens.join(' ')) await run(t);
    }
  }
  if (!found.size) return [];
  const ns = [...found.keys()];
  const items = (await env.DB.prepare(
    `SELECT n, id, kind, title, sec, dur, url, date FROM item WHERE n IN (${ns.map(() => '?').join(',')})`).bind(...ns).all()).results;
  const by = new Map(items.map(i => [i.n, i]));
  return ns.filter(n => by.has(n)).map(n => { const f = found.get(n), b = by.get(n); return { ...b, ...f, ref: b.id, id: f.id }; });
}

// The second where the words are said inside a piece.
function spot(raw, tokens) {
  let best = null, score = 0;
  let segs = [];
  try { segs = JSON.parse(raw); } catch (e) { return null; }
  for (let i = 0; i < segs.length; i++) {
    const near = norm(segs.slice(i, i + 2).map(s => s[1]).join(' '));
    const n = tokens.filter(t => near.includes(t)).length;
    if (n > score) { score = n; best = segs[i]; }
  }
  return best ? { at: best[0], text: segs.slice(segs.indexOf(best), segs.indexOf(best) + 3).map(s => s[1]).join(' ') } : null;
}

// ---- the sheikh's books: one piece at a time, with the book's link -------------
async function bookPiece(env, chat, it, at) {
  const c = await env.DB.prepare('SELECT at, raw FROM chunk WHERE item = ?1 AND at >= 0 AND at <= ?2 ORDER BY at DESC LIMIT 1')
    .bind(it.n, Math.max(0, at | 0)).first();
  if (!c) return say(env, chat, 'لم أجد هذا الموضع من الكتاب.');
  const last = await env.DB.prepare('SELECT max(at) AS m FROM chunk WHERE item = ?1').bind(it.n).first();
  const nav = [];
  if (c.at < (last ? last.m : 0)) nav.push({ text: 'التالي ◀', callback_data: `o|${it.n}|${c.at + 1}` });
  if (c.at > 0) nav.push({ text: '▶ السابق', callback_data: `o|${it.n}|${c.at - 1}` });
  const keys = [];
  if (nav.length) keys.push(nav);
  if (it.url) keys.push([{ text: '📥 الكتاب كاملًا (PDF)', url: it.url }]);
  return say(env, chat, cut(`📘 ${it.title}\n\n${c.raw}`, 4000), keys);
}

// ---- greetings and small talk, answered without searching ----------------------
const SMALL = [
  [/^(ال)?سلام عليكم|^السلام$/, 'وعليكم السلام ورحمة الله وبركاته 🌿\nأهلًا بك. اكتب سؤالك أو ما تبحث عنه في كلام الشيخ، أو اختر باباً:'],
  [/^(هلا|اهلا|أهلا|مرحبا|مرحبًا|هاي|صباح|مساء)/, 'أهلًا وسهلًا بك 🌿\nاكتب سؤالك أو ما تبحث عنه في كلام الشيخ، أو اختر باباً:'],
  [/^(كيف حالك|كيف الحال|كيفك|شلونك|كيف انت|كيف أنت)/, 'الحمد لله بخير، وأسأل الله أن تكون بخير 🌿\nبماذا أخدمك؟ اكتب سؤالك أو ما تبحث عنه في كلام الشيخ.'],
  [/^(شكرا|شكرًا|جزاك الله|جزاكم الله|بارك الله|الله يجزاك|يعطيك العافيه|يعطيك العافية)/, 'وإياك، بارك الله فيك 🌿\nإن احتجت شيئًا آخر فاكتبه.'],
  [/^(من انت|من أنت|ما انت|ما أنت|وش انت|ايش انت)/, 'أنا بوت البحث في أجوبة ودروس وصوتيات الشيخ قايد بن غانم الشابرة حفظه الله، من تطبيق «ابن الشابرة».\nأبحث لك في كلامه وكتبه، وأجمع لك ما قاله بالذكاء الاصطناعي مع الصوتيات والدقيقة.'],
];
function smallTalk(text) {
  const t = text.replace(/[؟?!.،,]+/g, ' ').replace(/\s+/g, ' ').trim();
  if (t.split(' ').length > 6) return null;
  for (const [re, reply] of SMALL) if (re.test(t)) return reply;
  return null;
}

// ---- who the sheikh is: from his own biography book -----------------------------
const ABOUT_RE = /(من هو|من هوا|نبذة|ترجمة|تعريف|سيرة|عرفني|عرّفني|تعرف).{0,25}(الشيخ|الشابرة|الشابره|قايد|ابن الشابرة)|^(الشيخ|ابن الشابرة)\s+(من هو|من)/;
async function aboutSheikh(env, chat, q) {
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const rows = (await env.DB.prepare(
    "SELECT c.raw, i.n, i.url, i.title FROM chunk c JOIN item i ON i.n = c.item WHERE i.kind = 'k' AND i.title LIKE '%ترجمة%' AND c.at >= 0 ORDER BY c.at LIMIT 8").all()).results;
  const text = rows.map(r => r.raw).join('\n\n');
  let a = '';
  if (text) {
    a = await llm(env, 'هذه ترجمة الشيخ قايد بن غانم الشابرة من كتاب ترجمته. عرّف بالشيخ تعريفاً مرتباً واضحاً بالعربية الفصحى من هذا النص فقط: ' +
      'اسمه ونسبه، ومولده وبلده، وطلبه للعلم وشيوخه، ونشاطه الدعوي ومؤلفاته، بقدر ما ورد. لا تضف شيئاً من عندك.\n\nالسؤال: ' + q + '\n\nالنص:\n' + cut(text, 9000), 1200);
  }
  const keys = rows.length && rows[0].url ? [[{ text: '📘 ترجمة الشيخ كاملة (PDF)', url: rows[0].url }]] : [];
  keys.push([{ text: '📚 الأبواب', callback_data: 'm|99' }]);
  if (!a) a = 'الشيخ قايد بن غانم الشابرة حفظه الله، من اليمن، ومن طلاب الشيخ يحيى بن علي الحجوري.\n' +
    'وتجد أجوبته ودروسه ومقالاته وكتبه في تطبيق «ابن الشابرة» وفي قناته: https://t.me/qaidghsh';
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text: '🌿 <b>عن الشيخ قايد بن غانم الشابرة</b>\n\n' + html(cut(a, 3600)),
    parse_mode: 'HTML', disable_web_page_preview: true, reply_markup: { inline_keyboard: keys } });
  if (!ok) await say(env, chat, cut(a, 4000), keys);
}

async function onText(env, chat, text, label) {
  if (!label) {
    const reply = smallTalk(text);
    if (reply) return say(env, chat, reply, topicKeys());
    if (ABOUT_RE.test(text.replace(/[ًٌٍَُِّْـ]/g, ''))) return aboutSheikh(env, chat, text);
  }
  if (norm(text).length < 2) return say(env, chat, 'اكتب ما تبحث عنه، مثل: حكم الأضحية، أو: الرد على الرافضة.');
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const hits = await search(env, text);
  if (!hits.length) {
    return say(env, chat, `لم أجد شيئًا عن «${cut(text, 80)}».\nجرّب كلمات أقل أو لفظًا آخر.`);
  }
  const tokens = tokensOf(text);
  const rows = [];
  for (const h of hits) {
    let at = -1;
    if (h.kind === 'a' && h.at >= 0) {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE id = ?1').bind(h.id).first();
      const s = c && spot(c.raw, tokens);
      at = s ? s.at : h.at;
    }
    const tail = at >= 0 ? ` ⏱ ${clock(at)}` : '';
    rows.push([{ text: `${ICON[h.kind]} ${cut(bare(h.title), 54 - tail.length)}${tail}`, callback_data: `o|${h.n}|${at}` }]);
  }
  if (env.GEMINI_KEY || env.AI) rows.push([{ text: '💡 اجمع لي ما قاله الشيخ', callback_data: 'g|0' }]);
  rows.push([{ text: '📚 الأبواب', callback_data: 'm|99' }]);
  await say(env, chat,
    `نتائج البحث عن «${cut(label || text, 80)}»:\n🎧 صوتية   📝 جواب أو مقالة   ⏱ الدقيقة التي ورد فيها الكلام\nاضغط على ما تريد.`, rows);
  // A question gets the gathered answer by itself.
  if (!label && (isQuestion(text) || norm(text).split(' ').length >= 2) && (env.GEMINI_KEY || env.AI)) await answerFor(env, chat, text);
}

// ---- one item -------------------------------------------------------------

const getItem = (env, n) => env.DB.prepare('SELECT * FROM item WHERE n = ?1').bind(n).first();

async function open(env, chat, n, at) {
  const it = await getItem(env, n);
  if (!it) return say(env, chat, 'لم يعد هذا موجودًا. ابحث من جديد.');
  if (it.kind === 'k') return bookPiece(env, chat, it, at);
  if (it.kind !== 'a') return article(env, chat, it);
  let text = `🎧 ${it.title}\n📂 ${it.sec}` + (it.dur ? `\n⏱ المدة: ${clock(it.dur)}` : '');
  const keys = [];
  if (at >= 0) {
    const c = await env.DB.prepare(
      'SELECT raw FROM chunk WHERE item = ?1 AND at <= ?2 AND at >= 0 ORDER BY at DESC LIMIT 1').bind(n, at).first();
    let segs = [];
    try { segs = JSON.parse(c.raw); } catch (e) { /* no text */ }
    const i = Math.max(0, segs.findIndex(s => s[0] >= at));
    const words = segs.slice(i, i + 4).map(s => s[1]).join(' ');
    if (words) text += `\n\n📍 عند الدقيقة ${clock(at)}:\n«${cut(words, 500)}»`;
    keys.push([{ text: `📖 قراءة الكلام عند ${clock(at)}`, callback_data: `r|${n}|${at}` }]);
  }
  keys.push([{ text: '🎧 الصوتية', callback_data: `a|${n}` },
    ...(it.pieces ? [{ text: '📄 التفريغ', callback_data: `t|${n}` }] : [])]);
  if (it.pieces) keys.push([{ text: '🎧📄 الصوتية مع التفريغ', callback_data: `b|${n}` }]);
  if (it.pieces && at < 0) keys.push([{ text: '📖 قراءة التفريغ هنا', callback_data: `r|${n}|0` }]);
  return say(env, chat, text, keys);
}

async function channel(env) {
  const r = await env.DB.prepare("SELECT v FROM meta WHERE k = 'chat'").first();
  return r && r.v;
}

async function audio(env, chat, it) {
  const from = await channel(env);
  if (from && it.a) {
    const ok = await tg(env, 'copyMessage', { chat_id: chat, from_chat_id: from, message_id: it.a });
    if (ok) return;
  }
  const caption = `🎧 ${it.title}\n📂 ${it.sec}`;
  const ok = await tg(env, 'sendAudio', { chat_id: chat, audio: it.url, caption: cut(caption, 1000),
    title: cut(it.title, 120), performer: 'الشيخ قايد بن غانم الشابرة' });
  if (!ok) await say(env, chat, `${caption}\n\nالملف كبير، استمع إليه من هنا:\n${it.url}`);
}

async function fileText(env, it) {
  const rows = (await env.DB.prepare(
    'SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id').bind(it.n).all()).results;
  const lines = [it.title, 'الشيخ قايد بن غانم الشابرة — ' + it.sec, 'المدة: ' + clock(it.dur),
    'تفريغ آلي قد يقع فيه خطأ، والمرجع هو التسجيل الصوتي.', ''];
  for (const r of rows) lines.push(...lined(r.raw), '');
  return lines.join('\n');
}

function lined(raw) {
  const out = [];
  let segs = [];
  try { segs = JSON.parse(raw); } catch (e) { return out; }
  let start = 0, buf = '';
  for (const [sec, text] of segs) {
    if (!buf) start = sec;
    buf = (buf + ' ' + text.trim()).trim();
    if (buf.length >= 220) { out.push(`[${clock(start)}] ${buf}`, ''); buf = ''; }
  }
  if (buf) out.push(`[${clock(start)}] ${buf}`);
  return out;
}

async function transcript(env, chat, it) {
  if (!it.pieces) return say(env, chat, 'هذه الصوتية لم تُفرَّغ بعد.');
  const from = await channel(env);
  if (from && it.d) {
    const ok = await tg(env, 'copyMessage', { chat_id: chat, from_chat_id: from, message_id: it.d });
    if (ok) return;
  }
  const form = new FormData();
  form.append('chat_id', String(chat));
  form.append('caption', cut('📄 ' + it.title, 1000));
  form.append('document', new Blob([await fileText(env, it)], { type: 'text/plain' }),
    cut(it.title.replace(/[\\/:*?"<>|\n]+/g, ' '), 60) + '.txt');
  await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/sendDocument`, { method: 'POST', body: form });
}

async function read(env, chat, n, at) {
  const it = await getItem(env, n);
  if (!it) return;
  const c = await env.DB.prepare(
    'SELECT id, at, raw FROM chunk WHERE item = ?1 AND at >= 0 AND at <= ?2 ORDER BY at DESC LIMIT 1')
    .bind(n, Math.max(0, at)).first() ||
    await env.DB.prepare('SELECT id, at, raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY at LIMIT 1').bind(n).first();
  if (!c) return say(env, chat, 'هذه الصوتية لم تُفرَّغ بعد.');
  const prev = await env.DB.prepare('SELECT at FROM chunk WHERE id = ?1 AND item = ?2 AND at >= 0').bind(c.id - 1, n).first();
  const next = await env.DB.prepare('SELECT at FROM chunk WHERE id = ?1 AND item = ?2 AND at >= 0').bind(c.id + 1, n).first();
  const nav = [];
  if (next) nav.push({ text: 'التالي ◀', callback_data: `r|${n}|${next.at}` });
  if (prev) nav.push({ text: '▶ السابق', callback_data: `r|${n}|${prev.at}` });
  const keys = [];
  if (nav.length) keys.push(nav);
  keys.push([{ text: '🎧 الصوتية', callback_data: `a|${n}` }, { text: '📄 التفريغ كاملًا', callback_data: `t|${n}` }]);
  return say(env, chat, cut(`📖 ${it.title}\n\n${lined(c.raw).join('\n')}`, 4000), keys);
}

async function article(env, chat, it) {
  const rows = (await env.DB.prepare(
    'SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id').bind(it.n).all()).results;
  const head = `📝 ${it.title}\n📂 ${it.sec}` + (it.date ? `\n🗓 ${it.date}` : '') + '\n\n';
  const parts = [];
  let buf = head;
  for (const r of rows) {
    if (buf.length + r.raw.length > 3900) { parts.push(buf); buf = ''; }
    buf += (buf && buf !== head ? '\n\n' : '') + r.raw;
  }
  parts.push(buf);
  for (let i = 0; i < parts.length; i++) {
    const last = i === parts.length - 1;
    await say(env, chat, cut(parts[i], 4090),
      last && it.url ? [[{ text: '🔗 في قناة الشيخ', url: it.url }]] : null);
  }
}


// ---- the app's search (JSON) ------------------------------------------------
const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET, OPTIONS',
  'access-control-allow-headers': '*',
};
const json = (obj, status = 200) => new Response(JSON.stringify(obj), {
  status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=300', ...CORS },
});

async function collect(env, q, alts = []) {
  const found = new Map();
  for (const text of [q, ...alts]) {
    for (const h of await search(env, text, 10)) if (!found.has(h.n)) found.set(h.n, { h, text });
    if (found.size >= 14) break;
  }
  const out = [];
  for (const { h, text } of [...found.values()].slice(0, 14)) {
    const tokens = tokensOf(text);
    let at = -1, snippet = '', wide = '';
    if (h.id !== undefined && h.at !== undefined && h.at >= 0) {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE id = ?1').bind(h.id).first();
      if (c) {
        if (h.kind === 'a') {
          const s = spot(c.raw, tokens);
          if (s) { at = s.at; snippet = s.text; }
          // The whole piece around the words, so the model sees the question and the answer.
          try { wide = JSON.parse(c.raw).map(x => x[1]).join(' '); } catch (e) { /* none */ }
        } else snippet = c.raw;
      }
    }
    if (!snippet && h.kind !== 'a') {
      const c = await env.DB.prepare('SELECT raw FROM chunk WHERE item = ?1 AND at >= 0 ORDER BY id LIMIT 1').bind(h.n).first();
      if (c) snippet = c.raw;
    }
    out.push({ n: h.n, ref: h.ref, kind: h.kind, title: h.title, sec: h.sec, dur: h.dur, url: h.url, at, text: cut(snippet, 420), wide: cut(wide || snippet, 1400) });
  }
  return out;
}

async function apiSearch(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  const alts = url.searchParams.getAll('alt').map(x => x.trim().slice(0, 120)).filter(Boolean).slice(0, 4);
  if (norm(q).length < 2) return json({ results: [] });
  return json({ results: await collect(env, q, alts) });
}

// A short answer written only from what was found; each sentence points to
// the number of its passage.
async function gather(env, q, hits) {
  const top = hits.slice(0, 8);
  if (!top.length) return '';
  const t = await llm(env,
    'أنت باحث شرعي متقن، تكتب لطالب علم خلاصة ما قرره الشيخ قايد بن غانم الشابرة في السؤال، من المقاطع التالية فقط. افهم السؤال جيداً قبل أن تجيب.\n' +
    'تنبيه: المقاطع الصوتية تفريغ آلي لكلام مسموع، فيها كلام السائل وكلام الشيخ معاً، وفيها أخطاء في الألفاظ.\n' +
    '- افهم مراد الشيخ نفسه، وفرّق بين ما يحكيه السائل أو ما ينقله الشيخ عن غيره ليردّ عليه، وبين القول الذي يقرره الشيخ. لا تنسب إلى الشيخ قولاً حكاه ليردّه.\n' +
    '- ابدأ بخلاصة قول الشيخ في جملة واضحة (وبالحكم إن كان السؤال عن حكم)، ثم أدلته وتعليله وتفصيله كما ذكرها.\n' +
    '- المقاطع من صوتيات الشيخ وأجوبته ومقالاته وكتبه؛ فاجمع بينها جمعاً ذكياً، وقدّم الأوضح والأصرح، ولا تكرر المعنى.\n' +
    '- اكتب بالعربية الفصحى فقرات متصلة مفهومة من ثلاث إلى ست فقرات، ولا تنسخ أسطر التفريغ كما هي، ولا تجعل كل جملة في سطر.\n' +
    '- اترك كل عبارة مضطربة أو غير مفهومة من التفريغ، ولا تذكرها.\n' +
    '- لا تضف حكماً أو معلومة أو دليلاً من عندك. انقل الآيات والأحاديث كما ذكرها الشيخ.\n' +
    '- ضع في آخر كل فقرة رقم المقطع الذي أخذتها منه بين قوسين مثل [2].\n' +
    '- لا تنسب كلام الشيخ إلى النبي ﷺ، ولا تنسب إلى النبي ﷺ إلا حديثاً نقله الشيخ بلفظه.\n' +
    '- لا تقل «مقتبس من»؛ يكفي الرقم بين قوسين. ولا تكتب شروطاً أو تفصيلات لم يذكرها الشيخ.\n' +
    '- إن لم يتبيّن من المقاطع قول الشيخ في السؤال فاكتب: لا جواب.\n' +
    'السؤال: ' + q + '\nالمقاطع:\n' +
    top.map((h, i) => `[${i + 1}] ${h.title}${h.at >= 0 ? ' (الدقيقة ' + clock(h.at) + ')' : ''}: ${h.wide || h.text}`).join('\n\n'), 1400);
  const a = t.trim();
  return !a || /^لا جواب/.test(a) ? '' : a;
}

async function apiAnswer(env, url) {
  const q = (url.searchParams.get('q') || '').trim().slice(0, 200);
  if (norm(q).length < 2) return json({ answer: '', results: [] });
  const hits = await collect(env, q);
  return json({ answer: await gather(env, q, hits), results: hits });
}

// ---- telegram -------------------------------------------------------------

const HELLO = 'السلام عليكم ورحمة الله وبركاته\n\n' +
  'هذا بوت البحث بالذكاء الاصطناعي في أجوبة ودروس وصوتيات الشيخ قايد بن غانم الشابرة حفظه الله، من تطبيق «ابن الشابرة».\n\n' +
  'اختر باباً أو سلسلةً من الأزرار، أو اكتب سؤالك أو ما تبحث عنه، مثل:\n• الرد على الصوفية\n• حكم صلاة الجماعة\n• ما حكم الاحتفال بالمولد؟\n\n' +
  'فيجيبك من كلام الشيخ نفسه، وتظهر تحته الصوتيات والأجوبة المناسبة، ومع كل صوتية الدقيقة التي ورد فيها الكلام، فتختار: الصوتية، أو التفريغ، أو الاثنين معاً.\n\n' +
  'تنبيه: الجمع والتفريغ آليّان وقد يقع فيهما خطأ، والمرجع كلام الشيخ نفسه.\n\n' +
  '📢 قناة الشيخ على تليجرام: https://t.me/qaidghsh\n🎧 قناة الصوتيات والمرئيات: https://t.me/QaidSandVe';

// The chapters shown as buttons under /start: each one searches its words.
const TOPICS = [
  ['🕌 العقيدة', 'العقيدة التوحيد'], ['📜 التوحيد والشرك', 'التوحيد الشرك'],
  ['🛡 الرد على الصوفية', 'الصوفية'], ['🛡 الرد على الرافضة', 'الرافضة الشيعة'],
  ['🛡 الحزبية والإخوان', 'الحزبية الإخوان'], ['🧭 المنهج', 'المنهج السلفي'],
  ['💧 الطهارة', 'الطهارة الوضوء'], ['🕋 الصلاة', 'الصلاة'],
  ['🌙 الصيام', 'الصيام رمضان'], ['💰 الزكاة', 'الزكاة'],
  ['🕋 الحج والعمرة', 'الحج العمرة'], ['🤝 المعاملات', 'البيع الربا المعاملات'],
  ['💍 النكاح والطلاق', 'النكاح الزواج الطلاق'], ['👩 المرأة', 'المرأة الحجاب'],
  ['🌿 الأخلاق والآداب', 'الأخلاق الآداب'], ['💧 المواعظ والرقائق', 'موعظة القلب الموت'],
  ['📅 البدع والمحدثات', 'البدعة المحدثات'], ['📖 القرآن والتفسير', 'القرآن تفسير'],
];
const topicKeys = () => {
  const rows = [];
  for (let i = 0; i < TOPICS.length; i += 2) {
    rows.push(TOPICS.slice(i, i + 2).map((t, k) => ({ text: t[0], callback_data: `m|${i + k}` })));
  }
  rows.push([{ text: '📂 الدروس والسلاسل والتزكيات', callback_data: 's|99' }]);
  return rows;
};

// ---- the series (tabs built by tool/bot_index.py) ---------------------------
async function groups(env) {
  const r = await env.DB.prepare("SELECT v FROM meta WHERE k = 'groups'").first();
  try { return r ? JSON.parse(r.v) : []; } catch (e) { return []; }
}

async function groupMenu(env, chat) {
  const gs = await groups(env);
  if (!gs.length) return say(env, chat, 'لا توجد سلاسل بعد.');
  const rows = gs.map((g, i) => [{ text: `${g[0]} (${g[1].length})`, callback_data: `s|${i}` }]);
  rows.push([{ text: '📚 الأبواب', callback_data: 'm|99' }]);
  return say(env, chat, '📂 الدروس والسلاسل والتزكيات — اختر:', rows);
}

const PAGE = 10;
async function groupPage(env, chat, i, page) {
  const g = (await groups(env))[i];
  if (!g) return groupMenu(env, chat);
  const ids = g[1];
  const pages = Math.max(1, Math.ceil(ids.length / PAGE));
  page = Math.min(Math.max(0, page | 0), pages - 1);
  const part = ids.slice(page * PAGE, page * PAGE + PAGE);
  const got = (await env.DB.prepare(
    `SELECT n, id, title, dur FROM item WHERE id IN (${part.map(() => '?').join(',')})`).bind(...part).all()).results;
  const by = new Map(got.map(r => [r.id, r]));
  const rows = [];
  part.forEach((id, k) => {
    const r = by.get(id);
    if (!r) return;
    const tail = r.dur ? ` ⏱ ${clock(r.dur)}` : '';
    rows.push([{ text: `${page * PAGE + k + 1}. ${cut(bare(r.title), 50 - tail.length)}${tail}`, callback_data: `o|${r.n}|-1` }]);
  });
  const nav = [];
  if (page + 1 < pages) nav.push({ text: 'التالي ◀', callback_data: `p|${i}|${page + 1}` });
  if (page > 0) nav.push({ text: '▶ السابق', callback_data: `p|${i}|${page - 1}` });
  if (nav.length) rows.push(nav);
  rows.push([{ text: '📂 السلاسل', callback_data: 's|99' }, { text: '📚 الأبواب', callback_data: 'm|99' }]);
  return say(env, chat, `${g[0]}\n${ids.length} مادة` + (pages > 1 ? ` — صفحة ${page + 1} من ${pages}` : '') + '\nاضغط على ما تريد:', rows);
}
const isQuestion = t => /[؟?]/.test(t) || /^(ما|ماذا|هل|كيف|لماذا|متى|أين|اين|حكم|من)\s/.test(t.trim());

const esc = t => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
// The model's **bold** and *italic* marks become Telegram's own bold and italic.
const html = t => esc(t)
  .replace(/^#+\s*/gm, '')
  .replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>')
  .replace(/(^|[^*])\*([^*\n]+)\*/g, '$1<i>$2</i>')
  .replace(/^\s*[-*]\s+/gm, '• ');

async function answerFor(env, chat, q) {
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  const hits = await collect(env, q);
  const a = await gather(env, q, hits);
  if (!a && env.aiDown) return say(env, chat, 'الذكاء الاصطناعي مشغول الآن. النتائج فوق من البحث العادي في كلام الشيخ، فافتحها واقرأها، أو حاول بعد قليل.');
  if (!a) return say(env, chat, 'لم أجد في كلام الشيخ جواباً واضحاً لهذا. افتح النتائج واقرأها بنفسك، أو اكتب بلفظ آخر.');
  const refs = hits.slice(0, 8).map((h, i) => `[${i + 1}] ${cut(bare(h.title), 60)}${h.at >= 0 ? ' ⏱ ' + clock(h.at) : ''}`).join('\n');
  const warn = '<b>⚠️ تنبيه: هذا جمعٌ آليّ بالذكاء الاصطناعي، وقد يخطئ؛ والمرجع كلام الشيخ نفسه في الصوتيات والأجوبة أدناه.</b>';
  const text = `💡 <b>من كلام الشيخ عن «${esc(cut(q, 80))}»:</b>\n\n${warn}\n\n${html(cut(a, 3000))}\n\n${esc(refs)}\n\n${warn}`;
  const keys = hits.slice(0, 8).map((h, i) => [{ text: `[${i + 1}] ${ICON[h.kind]} ${cut(bare(h.title), 44)}`, callback_data: `o|${h.n}|${h.at}` }]);
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text, parse_mode: 'HTML', disable_web_page_preview: true,
    reply_markup: { inline_keyboard: keys } });
  if (!ok) return say(env, chat, cut(`💡 من كلام الشيخ عن «${cut(q, 80)}»:\n\n⚠️ تنبيه: هذا جمع آلي بالذكاء الاصطناعي، وقد يخطئ.\n\n${a}\n\n${refs}`, 4000), keys);
}

// ---- the general search (opened with a code) ---------------------------------
// Only a scrambled form of the code is kept here, since the code is public.
const OPEN_HASH = '27e45cc8ec6d206cb0ef2e5590764f83f64266aab58d4782c38c4434ef2dadb5';
const OPEN_DAYS = 30;
async function sha(t) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t));
  return [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');
}
async function getState(env, chat) {
  try { return await env.DB.prepare('SELECT mode, at FROM state WHERE chat = ?1').bind(chat).first(); } catch (e) { return null; }
}
const setState = (env, chat, mode) => env.DB.prepare(
  'INSERT OR REPLACE INTO state(chat, mode, at) VALUES(?1, ?2, ?3)').bind(chat, mode, Date.now()).run();
const clearState = (env, chat) => env.DB.prepare('DELETE FROM state WHERE chat = ?1').bind(chat).run();

const OPEN_HELLO = '🌐 فُتح البحث العام.\n\nاسأل عن أي شيء فأبحث لك في الإنترنت كله وأجيبك.\n' +
  'ولتصميم صورة ابدأ رسالتك بكلمة «صمم»، مثل: صمم صورة مسجد عند الغروب.\n\n' +
  'للرجوع إلى البحث في كلام الشيخ اكتب: خروج';

async function generalAnswer(env, chat, q) {
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'typing' });
  let t = '';
  if (env.GEMINI_KEY) {
    for (const model of [env.GEMINI_MODEL || 'gemini-3.5-flash', 'gemini-2.5-flash', 'gemini-3.5-flash-lite', 'gemini-2.5-flash-lite']) {
      try {
        const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
          method: 'POST',
          headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_KEY },
          signal: AbortSignal.timeout(40000),
          body: JSON.stringify({
            contents: [{ parts: [{ text: 'أجب بالعربية الفصحى جواباً واضحاً مرتباً، وابحث في الإنترنت إن احتجت.\n\n' + q }] }],
            tools: [{ google_search: {} }], generationConfig: { temperature: 0.4 },
          }),
        });
        const j = await r.json();
        t = j.candidates && j.candidates[0] && j.candidates[0].content &&
          (j.candidates[0].content.parts || []).map(x => x.text || '').join('');
        if (t) break;
        console.log('open', model, JSON.stringify(j).slice(0, 300));
      } catch (e) { console.log('open', model, String(e)); }
    }
  }
  if (!t) t = await llm(env, 'أجب بالعربية الفصحى جواباً واضحاً مرتباً:\n\n' + q, 1500);
  if (!t) return say(env, chat, 'الذكاء الاصطناعي مشغول الآن، حاول بعد قليل.');
  const ok = await tg(env, 'sendMessage', { chat_id: chat, text: html(cut(t, 3900)), parse_mode: 'HTML', disable_web_page_preview: true });
  if (!ok) await say(env, chat, cut(t, 4000));
}

async function makeImage(env, chat, q) {
  if (!env.AI) return say(env, chat, 'تصميم الصور غير متاح الآن.');
  await tg(env, 'sendChatAction', { chat_id: chat, action: 'upload_photo' });
  // The image model understands English best: the description is put into English first.
  const en = (await llm(env, 'Translate this image description into a short, vivid English prompt. Reply with the prompt only.\n\n' + q, 200)).trim() || q;
  try {
    const r = await env.AI.run('@cf/black-forest-labs/flux-1-schnell', { prompt: cut(en, 2000), steps: 6 });
    const b64 = r && (r.image || (r.result && r.result.image));
    if (!b64) throw new Error('no image');
    const bytes = Uint8Array.from(atob(b64), c => c.charCodeAt(0));
    const form = new FormData();
    form.append('chat_id', String(chat));
    form.append('caption', cut('🎨 ' + q, 1000));
    form.append('photo', new Blob([bytes], { type: 'image/jpeg' }), 'image.jpg');
    const res = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/sendPhoto`, { method: 'POST', body: form });
    if (!(await res.json()).ok) throw new Error('send');
  } catch (e) {
    console.log('image', String(e));
    await say(env, chat, 'لم أستطع تصميم الصورة الآن، حاول بوصف آخر أو بعد قليل.');
  }
}

// Returns true when the message was handled here.
async function openMode(env, chat, text) {
  const t = text.replace(/\s+/g, ' ').trim();
  if (/^ال?بحث ال?عام$/.test(t)) {
    await setState(env, chat, 'code');
    await say(env, chat, '🔐 أرسل الرمز.');
    return true;
  }
  const st = await getState(env, chat);
  if (!st) return false;
  if (st.mode === 'code') {
    if (await sha(t) === OPEN_HASH) {
      await setState(env, chat, 'open');
      await say(env, chat, OPEN_HELLO);
    } else {
      await clearState(env, chat);
      await say(env, chat, 'الرمز غير صحيح.');
    }
    return true;
  }
  if (st.mode === 'open') {
    if (Date.now() - st.at > OPEN_DAYS * 864e5) { await clearState(env, chat); return false; }
    if (/^خروج/.test(t)) {
      await clearState(env, chat);
      await say(env, chat, '📚 رجعت إلى البحث في كلام الشيخ. اكتب سؤالك أو اختر باباً:', topicKeys());
      return true;
    }
    if (/^\/(start|help)/.test(t)) { await clearState(env, chat); return false; }
    if (/^\//.test(t)) return false;
    if (/^(صمم|ارسم|اصنع صوره|اصنع صورة)/.test(t)) await makeImage(env, chat, t.replace(/^(صمم|ارسم|اصنع)\s*(لي\s*)?/, ''));
    else await generalAnswer(env, chat, t);
    return true;
  }
  return false;
}

async function update(env, u) {
  const m = u.message;
  if (m && m.chat && m.chat.type === 'private') {
    const text = (m.text || '').trim();
    if (!text) return say(env, m.chat.id, 'اكتب ما تبحث عنه كتابةً.');
    if (await openMode(env, m.chat.id, text)) return;
    if (/^\/(start|help)/.test(text)) {
      const sent = await say(env, m.chat.id, HELLO, topicKeys());
      // The welcome stays pinned at the top of the chat, with the sheikh's channels.
      if (sent && /^\/start/.test(text)) await tg(env, 'pinChatMessage', { chat_id: m.chat.id, message_id: sent.message_id, disable_notification: true });
      return;
    }
    if (/^\/(abwab|menu)/.test(text)) return say(env, m.chat.id, '📚 اختر باباً:', topicKeys());
    if (/^\/(durus|silsila)/.test(text)) return groupMenu(env, m.chat.id);
    return onText(env, m.chat.id, text.replace(/^\/\S+\s*/, '') || text);
  }
  const c = u.callback_query;
  if (c && c.message) {
    await tg(env, 'answerCallbackQuery', { callback_query_id: c.id });
    const chat = c.message.chat.id;
    const [op, a, b] = String(c.data || '').split('|');
    const n = parseInt(a, 10), at = parseInt(b, 10);
    if (!Number.isFinite(n)) return;
    if (op === 'g') {
      const m = (c.message.text || '').match(/«([^»]+)»/);
      if (!m) return;
      return answerFor(env, chat, m[1].replace(/…$/, ''));
    }
    if (op === 'm') {
      const t = TOPICS[n];
      if (t) return onText(env, chat, t[1], t[0].replace(/^\S+\s/, ''));
      return say(env, chat, '📚 اختر باباً:', topicKeys());
    }
    if (op === 's') return n === 99 ? groupMenu(env, chat) : groupPage(env, chat, n, 0);
    if (op === 'p') return groupPage(env, chat, n, Number.isFinite(at) ? at : 0);
    if (op === 'o') return open(env, chat, n, Number.isFinite(at) ? at : -1);
    if (op === 'r') return read(env, chat, n, Number.isFinite(at) ? at : 0);
    const it = await getItem(env, n);
    if (!it) return say(env, chat, 'لم يعد هذا موجودًا. ابحث من جديد.');
    if (op === 'a' || op === 'b') await audio(env, chat, it);
    if (op === 't' || op === 'b') await transcript(env, chat, it);
  }
}

export default {
  async fetch(request, env, ctx) {
    const u = new URL(request.url);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    if (request.method === 'GET' && u.pathname === '/api/search') {
      try { return await apiSearch(env, u); } catch (e) { return json({ results: [], error: String(e) }, 500); }
    }
    if (request.method === 'GET' && u.pathname === '/api/answer') {
      try { return await apiAnswer(env, u); } catch (e) { return json({ answer: '', results: [], error: String(e) }, 500); }
    }
    if (request.method !== 'POST') return new Response('ok');
    if (!env.HOOK || request.headers.get('x-telegram-bot-api-secret-token') !== env.HOOK) {
      return new Response('no', { status: 403 });
    }
    const upd = await request.json().catch(() => null);
    if (upd) ctx.waitUntil(update(env, upd).catch(e => console.log('error', String(e && e.stack || e))));
    return new Response('ok');
  },
};

