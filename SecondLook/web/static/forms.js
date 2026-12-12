document.querySelectorAll("form[data-pending-label]").forEach((form) => {
    const button = form.querySelector('button[type="submit"]');
    const label = button.querySelector("span");
    const original = label.textContent;

    form.addEventListener("submit", (event) => {
        if (button.disabled) {
            event.preventDefault();
            return;
        }
        form.setAttribute("aria-busy", "true");
        button.disabled = true;
        label.textContent = form.dataset.pendingLabel;
    });

    window.addEventListener("pageshow", () => {
        form.removeAttribute("aria-busy");
        button.disabled = false;
        label.textContent = original;
    });
});

const passwordToggle = document.querySelector("[data-password-toggle]");
if (passwordToggle) {
    const password = document.getElementById(passwordToggle.getAttribute("aria-controls"));
    passwordToggle.hidden = false;
    passwordToggle.addEventListener("click", () => {
        const show = password.type === "password";
        password.type = show ? "text" : "password";
        passwordToggle.setAttribute("aria-pressed", String(show));
    });
}
