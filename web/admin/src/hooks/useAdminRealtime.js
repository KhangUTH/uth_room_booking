import { useCallback, useEffect, useRef, useState } from "react";
import { createAdminRefreshQueue } from "../lib/adminRefreshQueue.js";
import { supabase } from "../lib/supabase.js";

const liveTables = new Set(["incident_reports", "profiles", "rooms", "equipment", "maintenance_proposals"]);

export default function useAdminRealtime() {
    const [revisions, setRevisions] = useState({});
    const refreshQueue = useRef(null);
    const requestRefresh = useCallback((source) => refreshQueue.current?.request(source), []);

    useEffect(() => {
        if (!supabase) return;
        let active = true;
        let connected = false;
        const queue = createAdminRefreshQueue((sources) => {
            setRevisions((current) => {
                const next = { ...current };
                for (const key of sources) next[key] = (next[key] ?? 0) + 1;
                return next;
            });
        }, () => document.visibilityState === "visible");
        refreshQueue.current = queue;
        function refresh(source) {
            if (active) queue.request(source);
        }
        const refreshWhenVisible = () => {
            if (document.visibilityState === "visible") refresh("all");
        };
        let channel;
        const subscribeTimer = setTimeout(() => {
            channel = supabase.channel("uth-admin-bookings", { config: { private: true } })
                .on("broadcast", { event: "booking_changed" }, () => {
                    refresh("bookings");
                })
                .on("broadcast", { event: "admin_data_changed" }, ({ payload }) => {
                    if (active && liveTables.has(payload?.source)) refresh(payload.source);
                })
                .subscribe((status) => {
                    if (!active) return;
                    connected = status === "SUBSCRIBED";
                    if (connected) refresh("all");
                });
        }, 0);
        const fallback = setInterval(() => {
            if (!connected && navigator.onLine) refreshWhenVisible();
        }, 15000);
        document.addEventListener("visibilitychange", refreshWhenVisible);
        window.addEventListener("online", refreshWhenVisible);
        return () => {
            active = false;
            clearTimeout(subscribeTimer);
            refreshQueue.current = null;
            queue.dispose();
            clearInterval(fallback);
            document.removeEventListener("visibilitychange", refreshWhenVisible);
            window.removeEventListener("online", refreshWhenVisible);
            if (channel) void supabase.removeChannel(channel);
        };
    }, []);

    return { ...revisions, requestRefresh };
}
