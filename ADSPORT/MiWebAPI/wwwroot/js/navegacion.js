/* Volver dentro de ADSPORT; el href sirve como destino al entrar por un enlace directo. */
(() => {
    "use strict";

    document.addEventListener("click", evento => {
        if (evento.defaultPrevented || evento.button !== 0 || evento.ctrlKey || evento.metaKey || evento.shiftKey || evento.altKey) return;
        const enlace = evento.target.closest?.("a[data-volver]");
        if (!enlace || enlace.target || enlace.hasAttribute("download")) return;

        let anterior;
        try { anterior = new URL(document.referrer); } catch { return; }
        if (anterior.origin !== window.location.origin || window.history.length < 2) return;

        evento.preventDefault();
        window.history.back();
    });
})();
