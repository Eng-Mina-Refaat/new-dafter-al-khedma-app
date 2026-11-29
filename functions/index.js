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
// معرّفات الفصول عربي وفيها مسافات وأقواس، فبنقبل أي معرّف ونشفّره في اسم الـ Topic.
const AUDIENCE_RE = /^(admins|(student|servant|class_students|class):.{1,300})$/s;

// لازم تبقى نفس PushService.topicFor في التطبيق بالظبط.
const encodeTopicPart = (value) => encodeURIComponent(value)
  .replace(/!/g, "%21").replace(/\*/g, "%2A").replace(/'/g, "%27")
  .replace(/\(/g, "%28").replace(/\)/g, "%29");
const topicFor = (audience) => {
  const i = audience.indexOf(":");
  if (i < 0) return encodeTopicPart(audience);
  return `${audience.slice(0, i)}_${encodeTopicPart(audience.slice(i + 1))}`;
};

// أنواع بتفضل جوه التطبيق بس (من غير إشعار على الموبايل) علشان ماتبقاش إزعاج.
const IN_APP_ONLY = new Set(["competition_started"]);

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

    if (IN_APP_ONLY.has(String(data.type || ""))) return;
    // إشعار التجربة: بنستنى 15 ثانية علشان المستخدم يلحق يقفل التطبيق
    if (data.type === "test") await new Promise((r) => setTimeout(r, 15000));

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

    const topic = topicFor(audience);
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
        // الخادم اتحذف: نشيل صلاحياته على الفصول والاجتماعات
        await removeAllGrants(uid).catch((e) =>
          logger.warn("تعذر مسح صلاحيات الخادم", { uid, error: e.message }));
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
        // رسالة للخادم: الأدمن قبله (أو رجّع فعّل حسابه)
        const name = String(after.name || "").trim();
        const wasRejected = oldStatus === "rejected";
        const now = new Date();
        await getFirestore().collection("notifications")
          .doc(`account_${uid}_${now.getTime()}`)
          .set({
            audience: `servant:${uid}`,
            type: "account_approved",
            title: wasRejected ? "✅ حسابك اتفعّل تاني" : "🎉 تم قبول حسابك",
            body: `أهلاً${name ? ` ${name}` : ""}! ${wasRejected
              ? "الأدمن رجّع فعّل حسابك في دفتر الخدمة."
              : "الأدمن وافق على حسابك في دفتر الخدمة."}\n` +
              "تقدر تسجّل دخول وتبدأ تستخدم التطبيق دلوقتي.",
            createdAt: now.toISOString(),
            expiresAt: Timestamp.fromDate(new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000)),
            senderUid: "system",
          });
      }
    } catch (error) {
      if (error.code === "auth/user-not-found") return;
      logger.error("فشل مزامنة حساب الخادم", { uid, error: error.message });
    }
  }
);

/**
 * صلاحيات الخدام: طلب الانضمام بالكود.
 *
 * الخادم بيكتب مستند في access_requests/{uid}__{code} فيه الكود بس
 * (status = "new"). الدالة دي بتدوّر على الكود في الفصول (بصلاحيات السيرفر،
 * لأن الخادم نفسه مابيقدرش يقرا فصول مش بتاعته):
 *   - كود فصل      -> طلب خادم فصل، بيروح لأمناء الاجتماع (ولو مفيش: للأدمن)
 *   - كود أمين     -> طلب أمانة اجتماع، بيروح للأدمن
 *   - legacy=true  -> الكود كان محفوظ على موبايل الخادم من النسخة القديمة
 *                     (يعني كان شغال بيه فعلًا): الصلاحية بتتسجل تلقائي،
 *                     للحسابات القديمة بس وفي فترة النقل بس.
 * الإعدادات (اختياري) في app_config/access:
 *   legacyOpen (bool), legacyUntil (ISO), legacyAccountsBefore (ISO)
 */
const LEGACY_DEFAULTS = {
  legacyUntil: "2027-02-01T00:00:00Z",
  legacyAccountsBefore: "2026-12-08T00:00:00Z",
};

function classShortName(c) {
  const year = String(c.classYear || "").replace("سنة", "").trim();
  const base = year || String(c.className || "").trim();
  const gender = String(c.classGender || "").trim();
  return [base, gender].filter((p) => p).join(" ");
}

function toIso(value) {
  if (!value) return "";
  if (typeof value === "string") return value;
  if (typeof value.toDate === "function") return value.toDate().toISOString();
  if (value instanceof Date) return value.toISOString();
  return "";
}

async function legacyAllowed(db, user) {
  const cfgDoc = await db.doc("app_config/access").get();
  const cfg = { ...LEGACY_DEFAULTS, ...(cfgDoc.exists ? cfgDoc.data() : {}) };
  if (cfg.legacyOpen === false) return false;
  const now = new Date().toISOString();
  if (now >= toIso(cfg.legacyUntil)) return false;
  const created = toIso(user.createdAt);
  if (!created) return false;
  return created < toIso(cfg.legacyAccountsBefore);
}

async function removeAllGrants(uid) {
  const db = getFirestore();
  for (const col of ["class_grants", "meeting_grants"]) {
    const snap = await db.collection(col).where("uid", "==", uid).get();
    const batch = db.batch();
    snap.docs.forEach((d) => batch.delete(d.ref));
    if (!snap.empty) await batch.commit();
  }
}

exports.processAccessRequest = onDocumentWritten(
  "access_requests/{id}",
  async (event) => {
    const after = event.data?.after;
    if (!after || !after.exists) return;
    const d = after.data();
    if (d.status !== "new") return;

    const db = getFirestore();
    const ref = after.ref;
    const nowIso = () => new Date().toISOString();
    const finish = (fields) => ref.update({ ...fields, updatedAt: nowIso() });

    const uid = String(d.uid || "");
    const code = String(d.code || "").trim();
    if (!uid || !event.params.id.startsWith(`${uid}__`) || !code || code.length > 100) {
      return finish({ status: "invalid", reason: "bad_request" });
    }

    try {
      const userSnap = await db.doc(`users/${uid}`).get();
      const user = userSnap.exists ? userSnap.data() : null;
      if (!user || user.status !== "approved" || user.isDeleted === true) {
        return finish({ status: "invalid", reason: "account" });
      }

      // كود فصل ولا كود أمين اجتماع؟
      let kind = "class";
      let cls = null;
      let q = await db.collection("classes").where("classCode", "==", code).limit(1).get();
      if (!q.empty) {
        cls = q.docs[0];
      } else {
        q = await db.collection("classes").where("adminCode", "==", code).limit(1).get();
        if (!q.empty) {
          cls = q.docs[0];
          kind = "meeting";
        }
      }
      if (!cls) return finish({ status: "invalid", reason: "code" });

      const c = cls.data();
      const adminCode = String(c.adminCode || "").trim();
      if (!adminCode || adminCode.includes("/")) {
        return finish({ status: "invalid", reason: "no_meeting" });
      }
      const meetingSnap = await db.doc(`church_meetings/${adminCode}`).get();
      const m = meetingSnap.exists ? meetingSnap.data() : {};
      const info = {
        kind,
        adminCode,
        churchId: String(m.churchId || c.churchId || ""),
        churchName: String(m.churchName || c.churchName || ""),
        meetingName: String(m.name || c.className || ""),
        classId: kind === "class" ? cls.id : "",
        classLabel: kind === "class" ? classShortName(c) : "",
        servantName: String(user.name || d.servantName || ""),
        servantPhone: String(user.phone || d.servantPhone || ""),
        servantChurchId: String(user.homeChurchId || ""),
      };

      const grantRef = kind === "class"
        ? db.doc(`class_grants/${cls.id}__${uid}`)
        : db.doc(`meeting_grants/${adminCode}__${uid}`);
      if ((await grantRef.get()).exists) {
        return finish({ ...info, status: "already" });
      }

      // الخادم كان شغال بالكود ده في النسخة القديمة
      if (d.legacy === true && await legacyAllowed(db, user)) {
        const grant = {
          uid,
          adminCode,
          churchId: info.churchId,
          servantName: info.servantName,
          servantPhone: info.servantPhone,
          source: "legacy",
          grantedBy: "system",
          grantedByName: "تلقائي (كان شغال قبل التحديث)",
          createdAt: nowIso(),
        };
        if (kind === "class") {
          Object.assign(grant, {
            classId: cls.id,
            classLabel: info.classLabel,
            meetingName: info.meetingName,
            churchName: info.churchName,
          });
        } else {
          Object.assign(grant, { meetingName: info.meetingName, churchName: info.churchName });
        }
        await grantRef.set(grant);
        if (!user.homeChurchId && info.churchId) {
          await userSnap.ref.update({ homeChurchId: info.churchId });
        }
        return finish({ ...info, status: "approved", decidedByName: "تلقائي" });
      }

      await finish({ ...info, status: "pending" });

      // إشعار لأمناء الاجتماع (طلبات الفصول) أو للأدمن
      const audiences = [];
      if (kind === "class") {
        const admins = await db.collection("meeting_grants")
          .where("adminCode", "==", adminCode).get();
        admins.forEach((g) => {
          const a = String(g.data().uid || "");
          if (a && a !== uid) audiences.push(`servant:${a}`);
        });
      }
      if (!audiences.length) audiences.push("admins");

      const now = new Date();
      const title = kind === "class"
        ? `🙋 طلب انضمام لفصل ${info.classLabel || info.meetingName}`
        : `🙋 طلب أمانة اجتماع ${info.meetingName}`;
      const where = [info.meetingName, info.churchName].filter((p) => p).join(" — ");
      const body = `${info.servantName}${info.servantPhone ? ` (${info.servantPhone})` : ""}` +
        `${where ? `\n${where}` : ""}\nافتح «طلبات الانضمام» علشان تقبل أو ترفض.`;
      const batch = db.batch();
      audiences.forEach((audience, i) => {
        batch.set(db.collection("notifications").doc(`accessreq_${now.getTime()}_${uid}_${i}`), {
          audience,
          type: "access_request",
          title,
          body,
          classId: info.classId || null,
          createdAt: now.toISOString(),
          expiresAt: Timestamp.fromDate(new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000)),
          senderUid: "system",
        });
      });
      await batch.commit();
    } catch (error) {
      logger.error("فشل معالجة طلب الانضمام", { id: event.params.id, error: error.message });
      await finish({ status: "invalid", reason: "error" }).catch(() => {});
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
    // (الاسم القديم اتساب زي ما هو، بس الدالة دلوقتي بتعمل 3 حاجات كل يوم 9 الصبح)
    const db = getFirestore();
    const today = cairoToday();
    const monthKey = `${today.year}-${String(today.month).padStart(2, "0")}`;
    const dayKey = `${monthKey}-${String(today.day).padStart(2, "0")}`;
    const isLastWeekdayOfMonth = today.day + 7 > today.daysInMonth;
    const now = new Date();
    const inMs = (h) => Timestamp.fromDate(new Date(now.getTime() + h * 60 * 60 * 1000));

    // بيكتب الإشعار مرة واحدة بس (لو موجود بنفس المعرّف بيتجاهله)
    const createOnce = async (id, data) => {
      const ref = db.collection("notifications").doc(id);
      if ((await ref.get()).exists) return false;
      await ref.set({ ...data, createdAt: now.toISOString(), senderUid: "system" });
      return true;
    };

    const classes = await db.collection("classes").get();
    for (const classDoc of classes.docs) {
      try {
        const c = classDoc.data() || {};
        const meetingWeekday = WEEKDAYS[String(c.meetingDay || "الجمعة").trim()] ?? 5;
        const isMeetingDay = meetingWeekday === today.weekday;
        const year = String(c.classYear || "").replace("سنة", "").trim();
        const className = [year || String(c.className || "").trim(), String(c.classGender || "").trim()]
          .filter(Boolean).join(" ");
        const meetingName = String(c.className || "").trim();
        const church = String(c.churchName || "").trim();

        // 1) تذكير يوم الاجتماع: للمخدومين وللخدام
        if (isMeetingDay) {
          await createOnce(`meeting_srv_${classDoc.id}_${dayKey}`, {
            audience: `class:${classDoc.id}`,
            type: "meeting_reminder",
            title: `النهارده اجتماع ${className || meetingName || "الفصل"} 🙏`,
            body: "ربنا يبارك خدمتك النهارده.\n" +
              "متنساش تسجّل الحضور والكروت، وتفتقد الغايبين من «قائمة الافتقاد».",
            expiresAt: inMs(24),
            classId: classDoc.id,
          });
          await createOnce(`meeting_${classDoc.id}_${dayKey}`, {
            audience: `class_students:${classDoc.id}`,
            type: "meeting_reminder",
            title: "مستنيينك النهارده 💜",
            body: `النهارده ميعاد ${meetingName ? `اجتماع ${meetingName}` : "الاجتماع"}` +
              `${church ? ` في ${church}` : ""}.\n` +
              "خدامك وأصحابك مستنيينك — متتأخرش علينا! 🙏",
            expiresAt: inMs(24),
            classId: classDoc.id,
          });
        }

        const students = await classDoc.ref.collection("students").get();

        // 4) رسالة افتقاد للمخدوم الغايب آخر اجتماعين ورا بعض.
        //    بتتبعت من يوم لـ 3 أيام بعد الاجتماع، بس لو الخدام سجّلوا حضور
        //    الاجتماعين (علشان مانبعتش "وحشتنا" لحد لو الفصل ماسجلش أصلًا).
        const daysSince = (today.weekday - meetingWeekday + 7) % 7;
        if (daysSince >= 1 && daysSince <= 3) {
          const dateKey = (offsetDays) => {
            const d = new Date(Date.UTC(today.year, today.month - 1, today.day - offsetDays));
            return d.toISOString().slice(0, 10);
          };
          const lastKey = dateKey(daysSince);
          const prevKey = dateKey(daysSince + 7);
          const isPresent = (options) => !!options && Object.entries(options).some(([card, v]) =>
            v === true && !card.includes("تحذير") && card !== "عيد الميلاد" && card !== "عيد ميلاد");
          const recorded = (key) => students.docs.some((s) => {
            const att = (s.data() || {}).attendance || {};
            return att[key] && Object.values(att[key]).some((v) => v === true);
          });
          if (recorded(lastKey) && recorded(prevKey)) {
            for (const s of students.docs) {
              const data = s.data() || {};
              const att = data.attendance || {};
              if (isPresent(att[lastKey]) || isPresent(att[prevKey])) continue;
              const first = String(data.name || "").trim().split(/\s+/)[0] || "";
              await createOnce(`miss_${s.id}_${lastKey}`, {
                audience: `student:${s.id}`,
                type: "absence_followup",
                title: `وحشتنا يا ${first} 💜`,
                body: `بقالنا اجتماعين مش شايفينك في ${className ? `فصل ${className}` : "الاجتماع"}.\n` +
                  `إحنا مستنيينك ${String(c.meetingDay || "الجمعة").trim()} الجاية إن شاء الله! ` +
                  "ولو فيه أي حاجة مضايقاك كلّم خادم فصلك 🙏",
                expiresAt: inMs(7 * 24),
                classId: classDoc.id,
                studentId: s.id,
              });
            }
          }
        }

        const monthPeople = [];
        for (const s of students.docs) {
          const data = s.data() || {};
          const b = validBirthDate(data.birthDate, today);
          if (!b || b.getUTCMonth() + 1 !== today.month) continue;
          const name = String(data.name || "");
          monthPeople.push({ name, day: b.getUTCDate() });

          // 2) تهنئة المخدوم يوم عيد ميلاده بالظبط
          if (b.getUTCDate() === today.day) {
            const first = name.trim().split(/\s+/)[0] || "";
            await createOnce(`bday_${s.id}_${today.year}`, {
              audience: `student:${s.id}`,
              type: "birthday_greeting",
              title: `كل سنة وانت طيب يا ${first} 🎂🎉`,
              body: `${church ? `كنيسة ${church} و` : ""}خدام ${className ? `فصل ${className}` : "فصلك"} ` +
                "بيقولولك كل سنة وانت طيب!\nربنا يفرّح قلبك ويبارك في عمرك ويحفظك دايمًا 💜",
              expiresAt: inMs(72),
              classId: classDoc.id,
              studentId: s.id,
            });
          }
        }

        // 3) أعياد ميلاد الشهر لخدام الفصل — آخر يوم اجتماع في الشهر
        if (isMeetingDay && isLastWeekdayOfMonth && monthPeople.length > 0) {
          monthPeople.sort((a, b) => a.day - b.day);
          const lines = monthPeople.map((p) => `• ${p.name} (${p.day}/${today.month})`);
          const sent = await createOnce(`birthdays_${classDoc.id}_${monthKey}`, {
            audience: `class:${classDoc.id}`,
            type: "birthdays",
            title: `🎂 أعياد ميلاد شهر ${MONTHS[today.month - 1]} (${monthPeople.length})`,
            body: `${className ? `فصل ${className}:\n` : ""}${lines.join("\n")}\n` +
              "احتفلوا بيهم في الاجتماع 🎉 — وتقدر تبعتلهم تهنئة واتساب من صفحة «أعياد الميلاد».",
            expiresAt: inMs(240),
            classId: classDoc.id,
          });
          if (sent) logger.info("اتبعت إشعار أعياد الميلاد", { classId: classDoc.id, count: monthPeople.length });
        }
      } catch (error) {
        logger.error("فشل المهام اليومية للفصل", { classId: classDoc.id, error: error.message });
      }
    }
  }
);

/**
 * تنظيف كل ساعة (توفير مساحة):
 * - سجل العمليات (audit_logs): بيتمسح بعد 48 ساعة.
 * - الإشعارات اللي معاد حذفها (expiresAt) عدّى.
 */
exports.hourlyCleanup = onSchedule(
  { schedule: "every 60 minutes", timeZone: "Africa/Cairo" },
  async () => {
    const db = getFirestore();
    const now = Date.now();

    const deleteQuery = async (query) => {
      let total = 0;
      for (let round = 0; round < 20; round++) {
        const snap = await query.limit(400).get();
        if (snap.empty) break;
        const batch = db.batch();
        snap.docs.forEach((d) => batch.delete(d.ref));
        await batch.commit();
        total += snap.size;
        if (snap.size < 400) break;
      }
      return total;
    };

    try {
      const cutoff = new Date(now - 48 * 60 * 60 * 1000).toISOString();
      const logs = await deleteQuery(
        db.collection("audit_logs").where("createdAt", "<", cutoff));
      const notifs = await deleteQuery(
        db.collection("notifications").where("expiresAt", "<", Timestamp.fromMillis(now)));
      if (logs || notifs) logger.info("تنظيف", { auditLogs: logs, notifications: notifs });
    } catch (error) {
      logger.error("فشل التنظيف", { error: error.message });
    }
  }
);
