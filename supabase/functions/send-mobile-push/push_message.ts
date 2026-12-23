export type PreparedPush = {
  notice_id: number;
  reminder: boolean;
  title: string;
  body: string;
  booking_id: string | null;
  expires_at: string | null;
};

export function buildPushMessage(
  token: string,
  push: PreparedPush,
  now = Date.now(),
) {
  let ttl = 3600;
  const data: Record<string, string> = {
    uth_notice_id: String(push.notice_id),
  };
  if (push.reminder) {
    if (!push.booking_id || !push.expires_at) return null;
    ttl = Math.min(180, Math.floor((Date.parse(push.expires_at) - now) / 1000));
    if (!Number.isFinite(ttl) || ttl <= 0) return null;
    data.booking_id = push.booking_id;
  }
  return {
    token,
    data,
    notification: { title: push.title, body: push.body },
    android: {
      ttl: `${ttl}s`,
      notification: {
        channel_id: "uth_updates",
        tag: "uth-notice-" + push.notice_id,
      },
    },
  };
}
