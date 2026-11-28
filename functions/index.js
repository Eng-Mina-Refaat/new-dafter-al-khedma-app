/**
 * دفتر الخدمة — إشعارات الموبايل (Push)
 *
 * أول ما مستند يتكتب في مجموعة `notifications` (نفس اللي جرس الإشعارات
 * بيقرا منها)، الدالة دي بتبعته كإشعار FCM للـ Topic المقابل للجمهور:
 *   admins                    -> admins
 *   student:{uid}             -> student_{uid}
 *   class_students:{classId}  -> class_students_{classId}
 *   class:{classId}           -> class_{classId}
 * التطبيق بيشترك في الـ Topics دي تلقائيًا (lib/core/push_service.dart).
 */
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const { setGlobalOptions } = require("firebase-functions/v2");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();
setGlobalOptions({
  region: process.env.FUNCTION_REGION || "us-central1",
  maxInstances: 5,
});

// الجماهير المسموح بيها بس (أي حاجة تانية بتتجاهل).
const AUDIENCE_RE =
  /^(admins|student:[A-Za-z0-9]{1,128}|class_students:[A-Za-z0-9_-]{1,128}|class:[A-Za-z0-9_-]{1,128})$/;

// ماتبعتش إشعارات لمستندات قديمة (مثلًا بيانات اتنقلت أو اتعدلت بعدين).
const MAX_AGE_MS = 24 * 60 * 60 * 1000;

const clip = (value, max) => {
  const text = String(value ?? "").trim();
  return text.length > max ? `${text.slice(0, max - 1)}…` : text;
};

exports.sendPushOnNotification = onDocumentWritten(
  "notifications/{notificationId}",
  async (event) => {
    const after = event.data?.after;
    if (!after || !after.exists) return; // اتحذف
    const data = after.data() || {};
    const before = event.data?.before?.exists ? event.data.before.data() : null;

    // تحديث مالوش لازمة (نفس النص ونفس الوقت) -> مانبعتش تاني.
    if (
      before &&
      before.title === data.title &&
      before.body === data.body &&
      before.createdAt === data.createdAt
    ) {
      return;
    }

    const audience = String(data.audience || "");
    if (!AUDIENCE_RE.test(audience)) {
      logger.warn("جمهور غير معروف، اتجاهل", { id: event.params.notificationId, audience });
      return;
    }

    const createdAt = Date.parse(data.createdAt || "");
    if (Number.isFinite(createdAt) && Date.now() - createdAt > MAX_AGE_MS) {
      return;
    }

    const title = clip(data.title, 120);
    const body = clip(data.body, 500);
    if (!title && !body) return;

    const topic = audience.replace(/[^a-zA-Z0-9\-_.~%]/g, "_");
    try {
      await getMessaging().send({
        topic,
        notification: { title, body },
        data: {
          notificationId: event.params.notificationId,
          type: String(data.type || ""),
          classId: String(data.classId || ""),
        },
        android: {
          priority: "high",
          collapseKey: event.params.notificationId.slice(0, 100),
          notification: {
            channelId: "high_importance_channel",
            tag: event.params.notificationId.slice(0, 100),
            color: "#7552C8",
          },
        },
        apns: { payload: { aps: { sound: "default" } } },
      });
      logger.info("اتبعت إشعار", { topic, type: data.type });
    } catch (error) {
      logger.error("فشل إرسال الإشعار", { topic, error: error.message });
    }
  }
);
