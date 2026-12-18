// RackPeek UI helpers — lightweight Blazor JSInterop primitives that don't
// fit cleanly into a Razor component on their own. Currently exposes a
// "dismiss me when the user interacts outside this element" helper used by
// the mobile nav dropdown.
//
// Public API (called from Blazor via JSInterop):
//   window.rackpeekUi.registerOutsideDismiss(id, containerSelector, dotnetRef, methodName)
//     Listens for clicks/touches/Escape outside `containerSelector` and
//     invokes `methodName` on the supplied .NET ref. Idempotent — calling
//     twice with the same id replaces the prior handler.
//
//   window.rackpeekUi.unregisterOutsideDismiss(id)
//     Removes the previously-registered handlers for `id`.

(function () {
    "use strict";

    const _state = new Map();

    function registerOutsideDismiss(id, containerSelector, dotnetRef, methodName) {
        unregisterOutsideDismiss(id);

        const dismiss = () => {
            dotnetRef.invokeMethodAsync(methodName).catch(() => {
                // Component already disposed — drop the call silently.
            });
        };

        const pointerHandler = (e) => {
            const container = document.querySelector(containerSelector);
            if (!container) return;
            if (container.contains(e.target)) return;
            dismiss();
        };

        const keyHandler = (e) => {
            if (e.key === "Escape") dismiss();
        };

        // Listen on pointerdown rather than click so the dropdown closes
        // immediately when interaction starts elsewhere — feels snappier and
        // also catches drags / scrolls beginning outside the menu.
        document.addEventListener("pointerdown", pointerHandler, true);
        document.addEventListener("keydown", keyHandler, true);

        _state.set(id, { pointerHandler, keyHandler });
    }

    function unregisterOutsideDismiss(id) {
        const entry = _state.get(id);
        if (!entry) return;
        document.removeEventListener("pointerdown", entry.pointerHandler, true);
        document.removeEventListener("keydown", entry.keyHandler, true);
        _state.delete(id);
    }

    window.rackpeekUi = { registerOutsideDismiss, unregisterOutsideDismiss };

    // Put the cursor in a dialog's first field as soon as it opens, so the
    // user can type straight away. Dialogs mark themselves with data-rpk-modal.
    const focusableField = "input:not([type=hidden]):not([disabled]), select:not([disabled]), textarea:not([disabled])";

    function focusNewModals(mutations) {
        for (const m of mutations) {
            for (const node of m.addedNodes) {
                if (!(node instanceof Element)) continue;
                const modal = node.matches("[data-rpk-modal]") ? node : node.querySelector("[data-rpk-modal]");
                const field = modal?.querySelector(focusableField);
                if (field) {
                    field.focus();
                    return;
                }
            }
        }
    }

    new MutationObserver(focusNewModals).observe(document.documentElement, { childList: true, subtree: true });

    // Escape closes the topmost dialog the same way clicking its backdrop does.
    document.addEventListener("keydown", e => {
        if (e.key !== "Escape" || e.defaultPrevented) return;
        const modals = document.querySelectorAll("[data-rpk-modal]");
        const backdrop = modals[modals.length - 1]?.querySelector(":scope > .absolute.inset-0");
        if (!backdrop) return;
        e.preventDefault();
        backdrop.click();
    });
})();
