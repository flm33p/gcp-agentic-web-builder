{{flutter_js}}
{{flutter_build_config}}
(function () {
  var scriptSrc = (document.currentScript && document.currentScript.src) || '';
  var baseUrl = '';
  if (/^https?:\/\//i.test(scriptSrc)) {
    baseUrl = scriptSrc.replace(/[^\/]*$/, '');
  } else {
    var blobMatch = (document.baseURI || window.location.href || '').match(/^blob:(https?:\/\/[^\/]+)/i);
    if (blobMatch) {
      baseUrl = blobMatch[1] + '/';
    } else if (/^https?:\/\//i.test(document.baseURI || '')) {
      baseUrl = document.baseURI.replace(/[^\/]*$/, '');
    } else {
      baseUrl = '/';
    }
  }
  var baseEl = document.getElementById('app-base-href');
  if (baseEl && /^https?:\/\//i.test(baseUrl)) {
    baseEl.setAttribute('href', baseUrl);
  }
  var canvasKitUrl = /^https?:\/\//i.test(baseUrl) ? (baseUrl + 'canvaskit/') : 'canvaskit/';
  var detail = document.getElementById('flutter-loader-detail');
  if (detail) {
    detail.textContent = 'Cargando motor Web (' + baseUrl + ')';
  }
  Promise.resolve()
    .then(function () {
      return _flutter.loader.load({
        config: {
          entrypointBaseUrl: baseUrl,
          canvasKitBaseUrl: canvasKitUrl
        },
        onEntrypointLoaded: async function (engineInitializer) {
          if (detail) detail.textContent = 'Inicializando motor Flutter CanvasKit...';
          var appRunner = await engineInitializer.initializeEngine({
            canvasKitBaseUrl: canvasKitUrl
          });
          if (detail) detail.textContent = 'Renderizando aplicación...';
          await appRunner.runApp();
        }
      });
    })
    .catch(function (err) {
      if (detail) {
        detail.style.color = '#FCA5A5';
        detail.textContent = 'Fallo en Flutter loader: ' + (err && (err.message || String(err))) + ' (base=' + baseUrl + ')';
      }
    });
})();
