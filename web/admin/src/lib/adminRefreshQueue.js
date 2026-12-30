export function createAdminRefreshQueue(publish, isVisible) {
    const pending = new Set();
    let timer;

    return {
        request(source) {
            pending.add(source);
            if (timer !== undefined || !isVisible()) return;
            timer = setTimeout(() => {
                timer = undefined;
                if (!isVisible()) return;
                const sources = pending.has("all") ? ["all"] : [...pending];
                pending.clear();
                publish(sources);
            }, 180);
        },
        dispose() {
            clearTimeout(timer);
            pending.clear();
        },
    };
}
