// Ödəniş cədvəli (müəllim və Qəşəm üçün eyni): sətirdə tələbə, sütunda ay; xanada həmin ay üçün ödənilən məbləğ.
// rows: [{ id, name, group, fee, paid, balance, months: [{ ym, paid, full, overdue, pay: { paid_on } }] }]
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const MONTHS = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avqust', 'sentyabr', 'oktyabr', 'noyabr', 'dekabr'];
const SHORT = ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avq', 'sen', 'okt', 'noy', 'dek'];
export const ptMoney = (n) => `${(Math.round(Number(n || 0) * 100) / 100).toFixed(2).replace(/\.00$/, '')} ₼`;
const ymLabel = (ym) => { const [y, m] = ym.split('-').map(Number); const n = MONTHS[m - 1]; return `${n[0].toLocaleUpperCase('az')}${n.slice(1)} ${y}`; };
const shortDay = (d) => { const x = new Date(String(d).slice(0, 10) + 'T00:00:00'); return isNaN(x) ? '' : `${x.getDate()} ${SHORT[x.getMonth()]}`; };
const longDay = (d) => { const x = new Date(String(d).slice(0, 10) + 'T00:00:00'); return isNaN(x) ? '' : `${x.getDate()} ${SHORT[x.getMonth()]} ${x.getFullYear()}`; };
export const ptShiftYm = (ym, k) => { const [y, m] = ym.split('-').map(Number); const d = new Date(y, m - 1 + k, 1); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`; };
const localToday = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };

// link=true — adına toxunanda tarixçə açılır (data-hist)
export function payTableHtml(rows, ym, { link = false, curYm = localToday().slice(0, 7) } = {}) {
  const end = ym > curYm ? ym : curYm;
  let start = rows.reduce((a, r) => (r.months[0] && r.months[0].ym < a ? r.months[0].ym : a), end);
  if (ptShiftYm(start, 11) < end) start = ptShiftYm(end, -11);
  const cols = []; for (let m = start; m <= end; m = ptShiftYm(m, 1)) cols.push(m);
  const groups = [...new Set(rows.map((r) => r.group || 'Qrupsuz'))].sort((a, b) => a.localeCompare(b, 'az', { numeric: true }));
  const cell = (r, c) => {
    const m = r.months.find((k) => k.ym === c);
    if (!m) return '<td class="pt-none" aria-label="hesab yoxdur">·</td>';
    if (m.paid > 0) return `<td class="${m.full ? 'pt-full' : 'pt-part'}"><strong>${ptMoney(m.paid)}</strong>${m.full ? '' : `<small>/ ${ptMoney(r.fee)}</small>`}${m.pay ? `<small>📅 ${esc(shortDay(m.pay.paid_on))}</small>` : ''}</td>`;
    return m.overdue ? `<td class="pt-due"><strong>${ptMoney(r.fee)}</strong><small>borc</small></td>` : '<td class="pt-wait"><small>gözlənilir</small></td>';
  };
  const head = `<tr><th class="pt-name">Tələbə</th>${cols.map((c) => `<th>${esc(ymLabel(c))}</th>`).join('')}<th>Cəmi ödənib</th><th>Borc</th></tr>`;
  const body = groups.map((g) => {
    const rs = rows.filter((r) => (r.group || 'Qrupsuz') === g);
    return `<tr class="pt-group"><th colspan="${cols.length + 3}">${esc(g)} · ${rs.length} tələbə</th></tr>` + rs.map((r) => `<tr>
      <th class="pt-name">${link ? `<button type="button" class="pt-who" data-hist="${esc(r.id)}">${esc(r.name)}</button>` : `<span class="pt-who">${esc(r.name)}</span>`}${r.fee ? `<small>aylıq ${ptMoney(r.fee)}</small>` : '<small>aylıq məbləğ yoxdur</small>'}</th>
      ${cols.map((c) => cell(r, c)).join('')}<td class="pt-sum">${ptMoney(r.paid)}</td><td class="${r.balance > 0.004 ? 'pt-debt' : 'pt-sum'}">${r.balance > 0.004 ? ptMoney(r.balance) : '—'}</td></tr>`).join('');
  }).join('');
  const tot = cols.map((c) => rows.reduce((a, r) => a + (r.months.find((k) => k.ym === c)?.paid || 0), 0));
  const foot = `<tr class="pt-total"><th class="pt-name">Cəmi</th>${tot.map((t) => `<td>${ptMoney(t)}</td>`).join('')}<td>${ptMoney(rows.reduce((a, r) => a + r.paid, 0))}</td><td>${ptMoney(rows.reduce((a, r) => a + Math.max(0, r.balance), 0))}</td></tr>`;
  return `<div class="pt-legend small"><span class="pt-full">yaşıl — ay tam ödənilib</span><span class="pt-part">sarı — qismən</span><span class="pt-due">qırmızı — borc</span><span class="muted">📅 — ödənilib işarəsinin tarixi</span></div>
    <div class="pt-wrap card"><table class="pay-table" id="payTable"><thead>${head}</thead><tbody>${body}</tbody><tfoot>${foot}</tfoot></table></div>`;
}

function loadScript(src) {
  return new Promise((ok, ko) => {
    const old = document.querySelector(`script[src="${src}"]`);
    if (old?.dataset.loaded) return ok();
    const el = document.createElement('script');
    el.src = src; el.async = true;
    el.onload = () => { el.dataset.loaded = '1'; ok(); };
    el.onerror = () => ko(new Error('Kitabxana yüklənmədi, interneti yoxlayın'));
    document.head.appendChild(el);
  });
}

// Cədvəli PDF kimi yükləmək (A4 üfüqi; sətirlər yarıdan kəsilmir, başlıq hər səhifədə təkrarlanır)
export async function downloadPayTablePdf(groupName) {
  const src = document.getElementById('payTable'); if (!src) return;
  await loadScript('https://cdn.jsdelivr.net/npm/html2canvas@1.4.1/dist/html2canvas.min.js');
  await loadScript('https://cdn.jsdelivr.net/npm/jspdf@2.5.2/dist/jspdf.umd.min.js');
  if (document.fonts?.ready) await document.fonts.ready;
  const box = document.createElement('div');
  box.className = 'pt-print';
  box.innerHTML = `<h2>Ödəniş cədvəli${groupName ? ' · ' + esc(groupName) : ''}</h2><p class="small muted">Hazırlanma tarixi: ${esc(longDay(localToday()))}</p>${document.querySelector('.pt-legend')?.outerHTML || ''}`;
  const table = src.cloneNode(true); table.removeAttribute('id'); box.appendChild(table);
  document.body.appendChild(box);
  try {
    const scale = 2, top0 = box.getBoundingClientRect().top;
    const canvas = await window.html2canvas(box, { scale, backgroundColor: '#ffffff', logging: false });
    const yOf = (el, k) => Math.round((el.getBoundingClientRect()[k] - top0) * scale);
    const thead = table.querySelector('thead'), hTop = yOf(thead, 'top'), hBot = yOf(thead, 'bottom');
    const bottoms = [...table.querySelectorAll('tbody tr, tfoot tr')].map((tr) => yOf(tr, 'bottom'));
    const { jsPDF } = window.jspdf;
    const pdf = new jsPDF({ unit: 'mm', format: 'a4', orientation: 'landscape', compress: true });
    const M = 8, W = 297 - 2 * M, Hmm = 210 - 2 * M, k = W / canvas.width, pageH = Math.floor(Hmm / k);
    let y = 0, page = 0;
    while (y < canvas.height - 2) {
      const head = page > 0 ? hBot - hTop : 0;
      let end = Math.min(canvas.height, y + pageH - head);
      if (end < canvas.height) { const fit = bottoms.filter((b) => b > y && b <= end); if (fit.length) end = fit[fit.length - 1]; }
      const part = document.createElement('canvas');
      part.width = canvas.width; part.height = head + (end - y);
      const ctx = part.getContext('2d');
      ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, part.width, part.height);
      if (head) ctx.drawImage(canvas, 0, hTop, canvas.width, head, 0, 0, canvas.width, head);
      ctx.drawImage(canvas, 0, y, canvas.width, end - y, 0, head, canvas.width, end - y);
      if (page) pdf.addPage();
      pdf.addImage(part.toDataURL('image/jpeg', 0.92), 'JPEG', M, M, W, part.height * k);
      y = end; page++;
    }
    const name = ('odenis-cedveli-' + (groupName ? groupName + '-' : '') + localToday()).replace(/[^\p{L}\p{N}]+/gu, '-').replace(/^-|-$/g, '');
    pdf.save(name + '.pdf');
  } finally { box.remove(); }
}
