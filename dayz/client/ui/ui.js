'use strict';
const $ = s => document.querySelector(s);
const send = (n, ...a) => window.mta && mta.triggerEvent(n, ...a);
const fit = () => document.documentElement.style.fontSize = Math.max(11, Math.min(innerWidth / 1920, innerHeight / 1080) * 16) + 'px';
addEventListener('resize', fit); fit();
// инвентарь крупнее худа и не мельчает на небольших экранах
const unit = () => document.documentElement.style.setProperty('--u',
  Math.max(15, Math.min(innerWidth / 1920, innerHeight / 1080) * 19) + 'px');
addEventListener('resize', unit); unit();
addEventListener('contextmenu', e => e.preventDefault());
const show = (id, on) => {
  if (!on && document.activeElement?.tagName === 'INPUT') document.activeElement.blur();
  $('#' + id).classList.toggle('hidden', !on);
  if (id === 'box' && on) { bsel = null; $('#bamt').value = 1; }
  if (id === 'inv' || id === 'box') $('#hud').style.visibility = on ? 'hidden' : '';   // не перекрывает окно
};

let data = {ground: [], inv: []}, sel = null, armed = 0;
const current = () => sel && data[sel.side].find(r => r.id === sel.id);

function list(el, side) {
  const top = el.scrollTop;
  const q = $('#search').value.trim().toLowerCase();
  const rows = data[side].filter(r => r.cat || !q || r.label.toLowerCase().includes(q));
  el.replaceChildren(...rows.filter((r, i) => !r.cat || (rows[i + 1] && !rows[i + 1].cat)).map(r => {
    const li = document.createElement('li');
    if (r.cat) { li.className = 'cat'; li.textContent = r.cat; return li; }
    li.className = (r.eq ? 'eq ' : '') + (sel && sel.side === side && sel.id === r.id ? 'sel' : '');
    const n = document.createElement('span'), c = document.createElement('b');
    n.textContent = r.label; c.textContent = r.count; li.append(n, c);
    li.onmousedown = e => {
      // повторный клик по выбранному = взять 1 / использовать (список перерисовывается, поэтому без dblclick)
      const again = sel && sel.side === side && sel.id === r.id && e.detail === 2;
      sel = {side, id: r.id}; render();
      if (e.button === 2) return act(side === 'ground' ? 'takeAll' : 'use', 1);
      if (e.button !== 0) return;
      if (e.shiftKey) return act(side === 'ground' ? 'takeAll' : 'dropAll', 1);
      if (again) act(side === 'ground' ? 'take' : 'use', 1);
    };
    return li;
  }));
  el.scrollTop = top;
}
function render() {
  if (sel && !current()) sel = null;
  list($('#ground'), 'ground'); list($('#mine'), 'inv');
  const r = current(), g = sel?.side === 'ground', m = sel?.side === 'inv';
  $('#iname').textContent = r ? `${r.label}${r.count > 1 ? ' × ' + r.count : ''}` : 'Выберите предмет';
  $('#idesc').textContent = r ? `${r.desc} Слотов: ${r.slots}.` : 'Нажмите на предмет в списке, чтобы увидеть описание и действия.';
  $('#dock').dataset.side = sel?.side || '';
  for (const [a, on] of [['take', g], ['takeAll', g], ['drop', m], ['dropAll', m], ['use', m]]) $(`[data-a=${a}]`).disabled = !on;
  $('[data-a=use]').textContent = (m && r?.btn) || 'Использовать';
}
function invData(d) {
  data = d;
  $('#gs').textContent = `слотов: ${d.gslots}`;
  $('#is').textContent = `${d.bag} · ${d.used}/${d.cap}`;
  $('#fill').style.transform = `scaleX(${Math.min(1, d.used / Math.max(1, d.cap))})`;
  $('#ck').textContent = d.key;
  render();
}
function act(a, n) {
  const amount = n || +$('#amt').value || 1;
  send('inv:act', a, sel ? sel.id : '', amount);
}
for (const b of document.querySelectorAll('[data-a]'))
  b.onclick = () => {
    if (b.dataset.a === 'die' && Date.now() > armed) {
      armed = Date.now() + 3000; b.classList.add('armed'); b.textContent = 'Точно? Ещё раз';
      return setTimeout(() => { b.classList.remove('armed'); b.textContent = 'Умереть'; }, 3000);
    }
    act(b.dataset.a);
  };
{
  const i = $('#amt'), step = d => i.value = Math.max(1, Math.min(999, (+i.value || 1) + d));
  i.onfocus = () => send('ui:typing', true);
  i.onblur = () => send('ui:typing', false);
  i.oninput = () => i.value = i.value.replace(/\D/g, '');
  i.onwheel = e => step(-Math.sign(e.deltaY));
  for (const b of document.querySelectorAll('[data-q]')) b.onclick = () => step(+b.dataset.q);
}
$('#search').oninput = render;
$('#search').onfocus = () => send('ui:typing', true);
$('#search').onblur = () => send('ui:typing', false);
// плотность окон: v — от 0.3 до 1 (1 − «Прозрачность окон» в F3)
function uiOpacity(d) { document.documentElement.style.setProperty('--o', Math.max(.3, Math.min(1, d.v))); }
function hudData(h) {
  Object.assign($('#hud').style, {left: h.x + 'px', top: h.y + 'px', width: h.w + 'px'});
  for (const row of document.querySelectorAll('[data-bar]')) {
    if (h.labels && h.labels[row.dataset.bar]) row.querySelector(".mid span").textContent = h.labels[row.dataset.bar];
    const v = h[row.dataset.bar];
    row.querySelector('b').textContent = v;
    row.querySelector('i').style.transform = `scaleX(${v / 100})`;
    row.classList.toggle('low', v < 25);
  }
}
// ---------- окно машины и палатки
var box = null, bsel = null;
const bside = s => s === 'store' ? box.store.rows : box.inv.rows;
const bcurrent = () => bsel && bside(bsel.side).find(r => r.id === bsel.id);
const bsend = (a, n) => send('box:act', a, bsel ? bsel.id : '', n || +$('#bamt').value || 1);
const make = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  return e;
};
function blist(el, side) {
  const top = el.scrollTop, rows = bside(side);
  el.replaceChildren(...rows.map(r => {
    if (r.cat) return make('li', 'cat', r.cat);
    const li = make('li', (r.eq ? 'eq ' : '') + (bsel && bsel.side === side && bsel.id === r.id ? 'sel' : ''));
    li.append(make('span', '', r.label), make('b', '', r.count));
    li.onmousedown = e => {
      bsel = {side, id: r.id}; brender();
      const one = side === 'store' ? 'take' : 'put';
      if (!box[one]) return;
      if (e.button === 2 || (e.button === 0 && e.shiftKey)) return bsend(one + 'All');
      if (e.button === 0 && e.detail === 2) bsend(one, 1);
    };
    return li;
  }));
  if (!rows.length) el.append(make('li', 'empty', 'пусто'));
  el.scrollTop = top;
}
function brender() {
  if (bsel && !bcurrent()) bsel = null;
  blist($('#store'), 'store'); blist($('#bmine'), 'inv');
  const r = bcurrent();
  $('#bname').textContent = r ? `${r.label} × ${r.count}` : 'Выберите предмет';
  $('#bdesc').textContent = r ? `${r.desc} Слотов: ${r.slots}.` : 'Описание и действия появятся здесь.';
  for (const a of ['take', 'takeAll', 'put', 'putAll']) {
    const t = a.startsWith('take');
    $(`[data-b=${a}]`).disabled = !(r && bsel.side === (t ? 'store' : 'inv') && box[t ? 'take' : 'put']);
  }
}
function boxData(d) {
  box = d;
  $('#btitle').textContent = d.title;
  $('#bkey').textContent = d.key;
  $('#box').classList.toggle('veh', !!d.status);
  if (d.status) {
    $('#srows').replaceChildren(...d.status.map(s => {
      const row = make('div', 'srow'), text = make('div', 'stext'), head = make('div'), acts = make('div', 'sbtns');
      head.append(make('strong', '', s.t), make('em', s.ok ? 'good' : 'bad', s.v));
      text.append(head);
      if (s.bar !== undefined) {
        const bar = make('div', 'bar'), i = make('i');
        i.style.transform = `scaleX(${Math.max(0, Math.min(1, s.bar))})`;
        bar.append(i); text.append(bar);
      }
      text.append(make('small', s.hok ? '' : 'bad', s.h));
      acts.append(...s.btns.map(b => {
        const e = make('button', '', b.text);
        e.disabled = !b.on; e.onclick = () => send('box:act', b.a, '', 1);
        return e;
      }));
      row.append(text, acts);
      return row;
    }));
    $('#bready').textContent = d.ready.text;
    $('#bready').className = d.ready.ok ? 'good' : 'bad';
  }
  $('#stitle').textContent = d.store.title;
  $('#sfoot').textContent = d.store.foot;
  $('#bfoot').textContent = d.inv.foot;
  $('#bnote').textContent = d.note || '';
  $('#bcheck').hidden = !d.check;
  if (d.check) {
    $('#bcheck input').checked = d.check.on;
    $('#bcheck span').textContent = d.check.text;
  }
  $('#bextra').replaceChildren(...(d.extra || []).map(b => {
    const e = make('button', b.warn ? 'primary' : '', b.text);
    e.disabled = !b.on; e.onclick = () => send('box:act', b.a, '', 1);
    return e;
  }));
  brender();
}
for (const b of document.querySelectorAll('[data-b]')) b.onclick = () => bsend(b.dataset.b);
$('#bcheck input').onclick = e => { e.preventDefault(); send('box:act', 'hide', '', 1); };
{
  const i = $('#bamt'), step = d => i.value = Math.max(1, Math.min(999, (+i.value || 1) + d));
  i.onfocus = () => send('ui:typing', true);
  i.onblur = () => send('ui:typing', false);
  i.oninput = () => i.value = i.value.replace(/\D/g, '');
  i.onwheel = e => step(-Math.sign(e.deltaY));
  for (const b of document.querySelectorAll('[data-bq]')) b.onclick = () => step(+b.dataset.bq);
}
send('ui:ready');
