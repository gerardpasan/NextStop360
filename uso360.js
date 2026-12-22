/* Contador de uso de las apps 360. Se carga así, cambiando el nombre de la app:
   <script src="uso360.js" data-app="shoplist360" defer></script>
   Para no contar tu navegador, abre una vez la web con ?nocontar=1 (deshacer: ?nocontar=0) */
(function () {
  'use strict';
  var URL_RPC = 'https://tvfcohlmputcscmqyllw.supabase.co/rest/v1/rpc/uso360_sumar';
  var CLAVE = 'sb_publishable_QvPHDQ6dEvkTzUUj3Rru7Q_FiFBjKiL'; // clave pública
  try {
    var app = document.currentScript && document.currentScript.dataset.app;
    if (!app || !/^https?:$/.test(location.protocol) ||
        /^(localhost|127\.0\.0\.1)$/.test(location.hostname)) return;

    var ls = window.localStorage, pre = 'uso360:' + app + ':';
    var q = new URLSearchParams(location.search).get('nocontar');
    if (q === '1') ls.setItem('uso360:nocontar', '1');
    if (q === '0') ls.removeItem('uso360:nocontar');

    var sumar = function (tipo) {
      if (ls.getItem('uso360:nocontar')) return Promise.resolve(false);
      return fetch(URL_RPC, {
        method: 'POST', keepalive: true,
        headers: { apikey: CLAVE, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_app: app, p_tipo: tipo })
      }).then(function (r) { return r.ok; }, function () { return false; });
    };
    // Suma una vez por valor de la marca; si falla (sin conexión), se reintenta otro día o al reabrir.
    var unaVez = function (tipo, valor) {
      if (ls.getItem(pre + tipo) === valor) return;
      ls.setItem(pre + tipo, valor);
      sumar(tipo).then(function (ok) { if (!ok) ls.removeItem(pre + tipo); });
    };

    var d = new Date();
    var hoy = d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate();
    var instalada = navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone), (display-mode: fullscreen), (display-mode: minimal-ui)').matches;

    if (instalada) {
      unaVez('instalacion', '1');
      if (!sessionStorage.getItem(pre + 'apertura')) {
        sessionStorage.setItem(pre + 'apertura', '1');
        sumar('apertura');
      }
    } else {
      unaVez('visita', hoy);
    }
    window.addEventListener('appinstalled', function () { unaVez('instalacion', '1'); });
  } catch (e) { /* el contador nunca debe romper la app */ }
})();
