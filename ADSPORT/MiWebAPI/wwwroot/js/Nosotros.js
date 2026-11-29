document.addEventListener("DOMContentLoaded", () => {
    "use strict";

    const main = document.getElementById("nosotros");
    if (!main) return;

    const motionPreference = window.matchMedia("(prefers-reduced-motion: reduce)");
    const sections = [...main.querySelectorAll(":scope > section")];

    // Las animaciones decorativas solo se ejecutan en las secciones visibles.
    if ("IntersectionObserver" in window) {
        const sectionObserver = new IntersectionObserver(entries => {
            entries.forEach(entry => {
                entry.target.classList.toggle("is-in-view", entry.isIntersecting);
            });
        });
        sections.forEach(section => sectionObserver.observe(section));
    }

    function updateVisibility() {
        document.body.classList.toggle("animations-paused", document.hidden);
    }
    document.addEventListener("visibilitychange", updateVisibility);
    updateVisibility();

    // Una entrada breve por elemento, sin calculos continuos de scroll ni del raton.
    const entranceAnimations = new Set();
    let revealObserver;

    if (!motionPreference.matches && "IntersectionObserver" in window && "animate" in Element.prototype) {
        revealObserver = new IntersectionObserver(entries => {
            entries.forEach(entry => {
                if (!entry.isIntersecting) return;
                revealObserver.unobserve(entry.target);
                if (motionPreference.matches) return;

                const animation = entry.target.animate([
                    { opacity: 0, translate: "0 24px" },
                    { opacity: 1, translate: "0 0" }
                ], {
                    duration: 600,
                    easing: "cubic-bezier(0.22, 1, 0.36, 1)"
                });
                entranceAnimations.add(animation);
                animation.finished.then(
                    () => entranceAnimations.delete(animation),
                    () => entranceAnimations.delete(animation)
                );
            });
        }, { rootMargin: "0px 0px -24px 0px" });

        main.querySelectorAll("[data-reveal], .split-title .title-line, .story-button, .lifestyle-word, .join-button")
            .forEach(element => revealObserver.observe(element));
    }

    motionPreference.addEventListener("change", event => {
        if (!event.matches) return;
        revealObserver?.disconnect();
        entranceAnimations.forEach(animation => animation.cancel());
        entranceAnimations.clear();
    });

    // Actualizar la barra como maximo una vez por fotograma y solo cuando cambie.
    const progressBar = document.getElementById("pageProgressBar");
    if (progressBar) {
        let scrollRange = 0;
        let pendingFrame = 0;

        function updateProgress() {
            pendingFrame = 0;
            const progress = scrollRange > 0
                ? Math.min(1, Math.max(0, window.scrollY / scrollRange))
                : 0;
            progressBar.style.transform = `scaleX(${progress})`;
        }

        function scheduleProgress() {
            if (!pendingFrame) pendingFrame = requestAnimationFrame(updateProgress);
        }

        function updateScrollRange() {
            scrollRange = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
            scheduleProgress();
        }

        window.addEventListener("scroll", scheduleProgress, { passive: true });
        window.addEventListener("resize", updateScrollRange, { passive: true });
        window.addEventListener("load", updateScrollRange, { once: true });
        window.addEventListener("pageshow", updateScrollRange);
        if ("ResizeObserver" in window) {
            // Incluye las imagenes y el encabezado/pie compartidos que llegan despues.
            const sizeObserver = new ResizeObserver(updateScrollRange);
            sizeObserver.observe(document.body);
        }
        updateScrollRange();
    }
});
