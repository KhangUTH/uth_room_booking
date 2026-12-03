import { useEffect, useState } from "react";
import { supabase } from "../lib/supabase.js";

const liveTables = new Set(["incident_reports", "profiles", "rooms", "equipment", "support_requests", "maintenance_proposals"]);

export default function useAdminRealtime() {
    const [revisions, setRevisions] = useState({});

    useEffect(() => {
        if (!supabase) return;
        let active = true;
        let connected = false;
        let refreshTimer;
        const pending = new Set();
        function refresh(source) {
            if (!active) return;
            pending.add(source);
            if (refreshTimer !== undefined || document.visibilityState !== "visible") return;
            refreshTimer = setTimeout(() => {
                refreshTimer = undefined;
                if (!active || document.visibilityState !== "visible") return;
                const sources = pending.has("all") ? ["all"] : [...pending];
                pending.clear();
                setRevisions((current) => {
                    const next = { ...current };
                    for (const key of sources) next[key] = (next[key] ?? 0) + 1;
                    return next;
                });
            }, 180);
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
            clearTimeout(refreshTimer);
            clearInterval(fallback);
            document.removeEventListener("visibilitychange", refreshWhenVisible);
            window.removeEventListener("online", refreshWhenVisible);
            if (channel) void supabase.removeChannel(channel);
        };
    }, []);

    return revisions;
}
