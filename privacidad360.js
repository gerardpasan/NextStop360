/* Compromiso de privacidad de las apps 360 (Appsis360 · GpM1978). Mismo archivo en todas las apps.
   Se carga así, con un resumen corto de lo que guarda la app:
   <script src="privacidad360.js" data-app="pitchplan360" data-nombre="PitchPlan360" data-resumen="…" defer></script>
   Y en el pie, un enlace que funciona también sin este archivo:
   <a href="https://appsis360.com/privacidad/#pitchplan360" target="_blank" rel="noopener" data-privacidad360>Privacidad</a>
   Al tocar el enlace se abre una ventana con el compromiso, el resumen y la política completa.
   Sin código ni estilos en línea: cumple la CSP estricta de las apps. */
(function () {
  'use strict';
  var s = document.currentScript || {}, d = s.dataset || {};
  var app = /^[a-z0-9]+$/.test(d.app || '') ? d.app : '';
  var nombre = d.nombre || 'Esta app', resumen = d.resumen || '';
  var POLITICA = 'https://appsis360.com/privacidad' + (app ? '#' + app : '');
  var AZUL = '#002b66', AMARILLO = '#ffcc00', FUENTE = '15px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif';
  var COMPROMISO = [
    'Lo que escribes solo se usa para que la app funcione.',
    'No vendemos, no cedemos ni compartimos tus datos con nadie para que los use.',
    'No los usamos para publicidad ni para hacer perfiles de nadie.',
    'Nunca te contactaremos por usar la app: ni correos, ni llamadas, ni mensajes. Los avisos que activas son solo de la propia app.',
    'Sin cuentas, sin anuncios y sin cookies de seguimiento. El contador de uso solo suma totales anónimos por día.',
    'Lo que se guarda en tu dispositivo es solo tuyo y lo puedes borrar cuando quieras.'
  ];
  var panel = null;

  function el(tag, css, txt) {
    var e = document.createElement(tag);
    if (css) for (var k in css) e.style.setProperty(k, css[k], 'important');
    if (txt != null) e.textContent = txt;
    return e;
  }
  function esc(e) { if (e.key === 'Escape') cerrar(); }
  function cerrar() { if (panel) { panel.remove(); panel = null; document.removeEventListener('keydown', esc); } }

  function abrir() {
    cerrar();
    var fondo = el('div', {
      position: 'fixed', inset: '0', 'z-index': '2147483001', background: 'rgba(0,0,0,.5)', display: 'flex',
      'align-items': 'center', 'justify-content': 'center', padding: '16px', 'box-sizing': 'border-box'
    });
    var dlg = el('div', {
      background: '#fff', color: '#14213d', 'border-radius': '14px', 'max-width': '480px', width: '100%',
      'max-height': '85vh', overflow: 'auto', padding: '18px 18px 14px', 'box-sizing': 'border-box',
      font: FUENTE, 'text-align': 'left', 'box-shadow': '0 12px 40px rgba(0,0,0,.35)', 'border-top': '6px solid ' + AMARILLO
    });
    dlg.setAttribute('role', 'dialog');
    dlg.setAttribute('aria-modal', 'true');
    dlg.setAttribute('aria-label', 'Privacidad de ' + nombre);
    dlg.appendChild(el('div', { 'font-size': '19px', 'font-weight': '800', color: AZUL, margin: '0 0 10px' }, '🔒 Tu privacidad en ' + nombre));
    dlg.appendChild(el('div', { 'font-weight': '700', margin: '0 0 4px' }, 'Nuestro compromiso'));
    var ul = el('ul', { margin: '0 0 12px', padding: '0 0 0 20px' });
    COMPROMISO.forEach(function (c) { ul.appendChild(el('li', { margin: '4px 0' }, c)); });
    dlg.appendChild(ul);
    if (resumen) {
      dlg.appendChild(el('div', { 'font-weight': '700', margin: '0 0 4px' }, 'Qué guarda ' + nombre));
      dlg.appendChild(el('p', { margin: '0 0 12px' }, resumen));
    }
    dlg.appendChild(el('p', { margin: '0 0 12px', color: '#3d4a5c', 'font-size': '14px' },
      'Responsable: Gerard Pasan Mora. Para ejercer tus derechos o preguntar por tus datos: soporte@appsis360.com.'));
    var pie = el('div', { display: 'flex', gap: '10px', 'align-items': 'center', 'justify-content': 'space-between', 'flex-wrap': 'wrap' });
    var a = el('a', { color: AZUL, 'font-weight': '700' }, 'Política de privacidad completa');
    a.href = POLITICA; a.target = '_blank'; a.rel = 'noopener';
    pie.appendChild(a);
    var ok = el('button', {
      all: 'unset', cursor: 'pointer', 'font-weight': '700', 'font-size': '14px', padding: '8px 14px',
      'border-radius': '8px', background: AZUL, color: '#fff', 'box-sizing': 'border-box'
    }, 'Entendido');
    ok.type = 'button';
    ok.addEventListener('click', cerrar);
    pie.appendChild(ok);
    dlg.appendChild(pie);
    fondo.appendChild(dlg);
    fondo.addEventListener('click', function (e) { if (e.target === fondo) cerrar(); });
    document.addEventListener('keydown', esc);
    panel = fondo;
    // Dentro de una ventana modal abierta, para que se pueda tocar.
    var modal = null;
    try { modal = document.querySelector('dialog:modal'); } catch (e) {}
    (modal || document.body || document.documentElement).appendChild(fondo);
    try { ok.focus({ preventScroll: true }); } catch (e) {}
    dlg.scrollTop = 0;
  }

  document.addEventListener('click', function (e) {
    var t = e.target && e.target.closest ? e.target.closest('[data-privacidad360]') : null;
    if (!t) return;
    e.preventDefault();
    e.stopPropagation();
    abrir();
  }, true);
  window.verPrivacidad360 = abrir;
})();
