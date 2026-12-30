import { buildPushMessage, type PreparedPush } from "./push_message.ts";

const now = Date.parse("2026-12-21T10:00:00Z");
const reminder: PreparedPush = {
  notice_id: 42,
  reminder: true,
  title: "Mã mời nhóm sắp hết hạn",
  body: "Nhóm còn dưới 3 phút để đủ thành viên.",
  booking_id: "booking-42",
  expires_at: "2026-12-21T10:02:10Z",
};

Deno.test("group reminder sends exact text, booking ID, notice tag and remaining TTL", () => {
  const message = buildPushMessage("device", reminder, now);
  if (
    !message || message.notification.title !== reminder.title ||
    message.notification.body !== reminder.body ||
    message.data.booking_id !== reminder.booking_id ||
    message.data.uth_notice_id !== "42" || message.android.ttl !== "130s" ||
    message.android.notification.tag !== "uth-notice-42"
  ) {
    throw new Error("Incorrect reminder payload");
  }
});

Deno.test("expired or malformed reminder is suppressed", () => {
  if (
    buildPushMessage("device", reminder, Date.parse(reminder.expires_at!)) !==
      null ||
    buildPushMessage("device", { ...reminder, expires_at: "invalid" }, now) !==
      null ||
    buildPushMessage("device", { ...reminder, booking_id: null }, now) !== null
  ) {
    throw new Error("Stale or malformed reminder accepted");
  }
});

Deno.test("ordinary push keeps existing payload and one-hour TTL", () => {
  const message = buildPushMessage("device", {
    ...reminder,
    reminder: false,
    title: "UTH Lab",
    body: "Bạn có thông báo mới.",
    booking_id: null,
    expires_at: null,
  }, now);
  if (
    !message || message.android.ttl !== "3600s" ||
    message.data.booking_id !== undefined ||
    message.notification.title !== "UTH Lab"
  ) {
    throw new Error("Ordinary push changed");
  }
});
