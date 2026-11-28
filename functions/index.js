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
const { onSchedule } = require("firebase-functions/v2/scheduler");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getMessaging } = require("firebase-admin/messaging");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");

initializeApp();
setGlobalOptions({
  region: process.env.DEPLOY_REGION || "us-central1",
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

/**
 * مزامنة حساب الخادم في Authentication مع قرار الأدمن في مجموعة `users`:
 *   - الأدمن حذف الخادم (المستند اتمسح أو isDeleted = true) -> حذف حساب الدخول.
 *   - الأدمن أوقفه (status = rejected)                       -> تعطيل الحساب وقفل جلساته.
 *   - الأدمن قبله تاني (status = approved)                    -> إعادة تفعيل الحساب.
 * ده بيشتغل من السيرفر، فبيتنفذ حتى لو موبايل الخادم مقفول أو من غير نت.
 */
exports.syncServantAuthAccount = onDocumentWritten(
  "users/{uid}",
  async (event) => {
    const uid = event.params.uid;
    const before = event.data?.before?.exists ? event.data.before.data() : null;
    const after = event.data?.after?.exists ? event.data.after.data() : null;

    // أمان: عمرنا ما نلمس حساب أدمن.
    const adminDoc = await getFirestore().collection("admins").doc(uid).get();
    if (adminDoc.exists) {
      logger.warn("مستند users لحساب أدمن، اتجاهل", { uid });
      return;
    }

    const auth = getAuth();
    const wasDeleted = !before || before.isDeleted === true;
    const isDeleted = !after || after.isDeleted === true;

    try {
      // 1) حذف
      if (isDeleted && !wasDeleted) {
        const record = await auth.getUser(uid).catch(() => null);
        if (!record) return; // اتحذف قبل كده
        if (String(record.email || "").toLowerCase().endsWith("@makhdom.com")) return;
        await auth.deleteUser(uid);
        logger.info("اتحذف حساب الخادم من Authentication", { uid });
        return;
      }
      if (!after) return;

      const oldStatus = before ? before.status : undefined;
      const newStatus = after.status;
      if (oldStatus === newStatus) return;

      // 2) إيقاف
      if (newStatus === "rejected") {
        await auth.updateUser(uid, { disabled: true });
        await auth.revokeRefreshTokens(uid);
        logger.info("اتوقف حساب الخادم", { uid });
        return;
      }

      // 3) إعادة تفعيل
      if (newStatus === "approved") {
        const record = await auth.getUser(uid).catch(() => null);
        if (record && record.disabled) {
          await auth.updateUser(uid, { disabled: false });
          logger.info("اتفعّل حساب الخادم تاني", { uid });
        }
      }
    } catch (error) {
      if (error.code === "auth/user-not-found") return;
      logger.error("فشل مزامنة حساب الخادم", { uid, error: error.message });
    }
  }
);

/**
 * أعياد ميلاد الشهر: كل يوم الساعة 9 الصبح (بتوقيت القاهرة) بنشوف لو النهارده
 * آخر يوم اجتماع في الشهر لأي فصل (آخر جمعة للفصول اللي اجتماعها الجمعة)،
 * ولو آه بنبعت لخدام الفصل إشعار بأسماء أعياد ميلاد الشهر كله.
 * الإشعار بيتكتب في notifications، فدالة sendPushOnNotification بتبعته للموبايلات.
 * مرة واحدة بس في الشهر لكل فصل (المعرّف ثابت).
 */
const WEEKDAYS = {
  "الأحد": 0, "الاثنين": 1, "الإثنين": 1, "الثلاثاء": 2, "الأربعاء": 3,
  "الخميس": 4, "الجمعة": 5, "السبت": 6,
};
const MONTHS = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
  "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"];

function cairoToday() {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit",
  }).formatToParts(new Date());
  const get = (t) => Number(parts.find((p) => p.type === t).value);
  const year = get("year");
  const month = get("month");
  const day = get("day");
  const weekday = new Date(Date.UTC(year, month - 1, day)).getUTCDay();
  const daysInMonth = new Date(Date.UTC(year, month, 0)).getUTCDate();
  return { year, month, day, weekday, daysInMonth };
}

function validBirthDate(raw, now) {
  const d = new Date(String(raw || ""));
  if (isNaN(d.getTime())) return null;
  const y = d.getUTCFullYear();
  if (y === 2000 && d.getUTCMonth() === 0 && d.getUTCDate() === 1) return null; // افتراضي
  if (y < 1930 || y > now.year - 3) return null; // مش متسجّل فعلًا
  return d;
}

exports.monthlyBirthdays = onSchedule(
  { schedule: "0 9 * * *", timeZone: "Africa/Cairo" },
  async () => {
    const db = getFirestore();
    const today = cairoToday();
    const monthKey = `${today.year}-${String(today.month).padStart(2, "0")}`;
    const isLastWeekday = today.day + 7 > today.daysInMonth;
    if (!isLastWeekday) return;

    const classes = await db.collection("classes").get();
    for (const classDoc of classes.docs) {
      try {
        const c = classDoc.data() || {};
        const target = WEEKDAYS[String(c.meetingDay || "الجمعة").trim()] ?? 5;
        if (target !== today.weekday) continue;

        const id = `birthdays_${classDoc.id}_${monthKey}`;
        const ref = db.collection("notifications").doc(id);
        if ((await ref.get()).exists) continue;

        const students = await classDoc.ref.collection("students").get();
        const people = [];
        students.forEach((s) => {
          const data = s.data() || {};
          const b = validBirthDate(data.birthDate, today);
          if (b && b.getUTCMonth() + 1 === today.month) {
            people.push({ name: String(data.name || ""), day: b.getUTCDate() });
          }
        });
        if (people.length === 0) continue;
        people.sort((a, b) => a.day - b.day);

        const year = String(c.classYear || "").replace("سنة", "").trim();
        const className = [year || String(c.className || "").trim(), String(c.classGender || "").trim()]
          .filter(Boolean).join(" ");
        const lines = people.map((p) => `• ${p.name} (${p.day}/${today.month})`);
        const now = new Date();
        await ref.set({
          audience: `class:${classDoc.id}`,
          type: "birthdays",
          title: `🎂 أعياد ميلاد شهر ${MONTHS[today.month - 1]} (${people.length})`,
          body: `${className ? `فصل ${className}:\n` : ""}${lines.join("\n")}\n` +
            "احتفلوا بيهم في الاجتماع 🎉 — وتقدر تبعتلهم تهنئة واتساب من صفحة «أعياد الميلاد».",
          createdAt: now.toISOString(),
          expiresAt: Timestamp.fromDate(new Date(now.getTime() + 10 * 24 * 60 * 60 * 1000)),
          classId: classDoc.id,
          senderUid: "system",
        });
        logger.info("اتبعت إشعار أعياد الميلاد", { classId: classDoc.id, count: people.length });
      } catch (error) {
        logger.error("فشل إشعار أعياد الميلاد", { classId: classDoc.id, error: error.message });
      }
    }
  }
);
