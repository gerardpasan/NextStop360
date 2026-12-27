/* Botón atrás de las apps 360 (Appsis360 · GpM1978). Mismo archivo en todas las apps.
   <script src="atras360.js" data-capas='["#modal:not(.hidden)", ".sheet.on"]' defer></script>
   - Cada ventana, hoja o menú abierto es una «capa». El botón atrás del móvil o del navegador cierra la de arriba.
   - La app puede añadir sus pantallas con window.capas360 = () => [fnCerrar, …] (de la más baja a la más alta).
   - En la pantalla principal, el primer «atrás» avisa «Pulsa atrás otra vez para salir» y el segundo sale.
   - Las ventanas comunes (avisos, privacidad, colores) y cualquier <dialog> abierto ya se reconocen solas.
   Sin código ni estilos en línea: cumple la CSP estricta de las apps. */
(function () {
  'use strict';
  var s = document.currentScript || {}, d = s.dataset || {};
  var extra = [];
  try { extra = JSON.parse(d.capas || '[]'); } catch (e) {}
  var SEL = ['dialog[open]', '[role="dialog"][aria-modal="true"]'].concat(extra.filter(function (x) { return typeof x === 'string'; }));
  var CIERRE = /^(✕|×|x|cerrar|cancelar|volver|atrás|← ?atrás|‹ ?atrás|entendido|listo|hecho|ok|aceptar)$/i;
  var CIERRE_ARIA = /(cerrar|volver|atr[aá]s|cancelar)/i;

  function visible(e) {
    if (!e || !e.isConnected) return false;
    if (e.tagName === 'DIALOG') return e.open;
    if (e.tagName === 'DETAILS') return e.open;
    var r = e.getBoundingClientRect(), st = getComputedStyle(e);
    return r.width > 0 && r.height > 0 && st.visibility !== 'hidden' && st.display !== 'none' && parseFloat(st.opacity || '1') > 0.05;
  }
  function abiertas() {
    var vistos = [], out = [];
    SEL.forEach(function (sel) {
      var l = [];
      try { l = document.querySelectorAll(sel); } catch (e) {}
      Array.prototype.forEach.call(l, function (el) {
        if (!visible(el)) return;
        // no contar una capa que está dentro de otra ya contada
        for (var i = 0; i < vistos.length; i++) if (vistos[i] === el || vistos[i].contains(el) || el.contains(vistos[i])) return;
        vistos.push(el); out.push(el);
      });
    });
    return out;
  }
  var PELIGRO = /(del|borr|elimin|remove|quitar|vaciar|reset)/i;
  function cerrar(el) {
    var bs = el.querySelectorAll('button,a,[role="button"]');
    var mejor = null, nivel = 0;
    for (var i = 0; i < bs.length; i++) {
      var b = bs[i];
      if (!visible(b)) continue;
      var t = (b.textContent || '').trim(), a = b.getAttribute('aria-label') || b.getAttribute('title') || '';
      var oc = b.getAttribute('onclick') || '', ic = b.querySelector('.fa-xmark,.fa-times,.fa-circle-xmark,.fa-arrow-left,.fa-chevron-left');
      if (PELIGRO.test(oc) || PELIGRO.test(a)) continue;           // nunca pulsar algo que borre
      var n = 0;
      if (/close|cerrar|hide|volver|back/i.test(oc)) n = 4;
      else if (CIERRE_ARIA.test(a)) n = 3;
      else if (/^(✕|×|cerrar|volver|← ?atrás|‹ ?atrás)$/i.test(t)) n = 3;
      else if (ic && !t.replace(/\s/g, '')) n = 2;
      else if (CIERRE.test(t)) n = 1;
      if (n > nivel) { nivel = n; mejor = b; if (n === 4) break; }
    }
    if (mejor) { mejor.click(); return; }
    if (el.tagName === 'DETAILS') { el.open = false; return; }
    if (el.tagName === 'DIALOG') { try { el.close(); } catch (e) {} return; }
    el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  }
  function capas() {
    var L = [];
    try { if (typeof window.capas360 === 'function') L = (window.capas360() || []).filter(function (f) { return typeof f === 'function'; }); } catch (e) {}
    abiertas().forEach(function (el) { L.push(function () { cerrar(el); }); });
    return L;
  }

  // Historial: [0 base] [1 guarda] [2..n capas]
  var n = 0, ignorar = 0, saliendo = false, avisoHasta = 0, toast = null;
  try { history.replaceState({ a360: 0 }, ''); history.pushState({ a360: 1 }, ''); n = 1; } catch (e) { return; }

  function sincroniza() {
    if (saliendo) return;
    var obj = 1 + capas().length;
    // la pantalla abierta por la app con #… aún no lleva marca: sin ella, «atrás» no sabría cerrar la ventana
    if (n < obj && (!history.state || history.state.a360 !== n)) { try { history.replaceState({ a360: n }, ''); } catch (e) { return; } }
    while (n < obj) { n++; try { history.pushState({ a360: n }, ''); } catch (e) { return; } }
    if (n > obj) {
      var k = n - obj, st = history.state;
      n = obj;
      // si al cerrar la ventana la app ya ha cambiado de pantalla (#…), retroceder desharía ese cambio
      if (!st || st.a360 !== obj + k) return;
      ignorar++; history.go(-k);
    }
  }
  function aviso() {
    if (toast) toast.remove();
    toast = document.createElement('div');
    toast.textContent = 'Pulsa atrás otra vez para salir';
    toast.setAttribute('role', 'status');
    var css = { position: 'fixed', left: '50%', bottom: 'calc(24px + env(safe-area-inset-bottom, 0px))', transform: 'translateX(-50%)',
      'z-index': '2147483002', background: 'rgba(20,20,20,.92)', color: '#fff', padding: '10px 16px', 'border-radius': '20px',
      font: '15px/1.3 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif', 'pointer-events': 'none' };
    for (var k in css) toast.style.setProperty(k, css[k], 'important');
    (document.body || document.documentElement).appendChild(toast);
    setTimeout(function () { if (toast) { toast.remove(); toast = null; } }, 2500);
  }

  window.addEventListener('popstate', function (e) {
    if (ignorar > 0) { ignorar--; return; }
    if (saliendo) return;
    var st = e.state && typeof e.state.a360 === 'number' ? e.state.a360 : null;
    if (st === null) return;           // navegación propia de la app (por ejemplo, pestañas con #): no se toca
    var k = n - st; n = st;
    for (var i = 0; i < k; i++) { var L = capas(); if (L.length) L[L.length - 1](); }
    if (st === 0) {
      if (Date.now() < avisoHasta) { saliendo = true; history.back(); return; }
      avisoHasta = Date.now() + 2500; aviso();
      try { history.pushState({ a360: 1 }, ''); n = 1; } catch (e2) {}
    }
    setTimeout(sincroniza, 60);
  });
  document.addEventListener('click', function () { setTimeout(sincroniza, 80); }, true);
  document.addEventListener('keyup', function () { setTimeout(sincroniza, 80); }, true);
  setInterval(sincroniza, 500);
})();
