const { onRequest } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

const ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

function generateRotatingToken(venueCode, bucket) {
  let hash = 0x811c9dc5;
  const input = `${venueCode.toUpperCase()}:${bucket}`;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) & 0x7fffffff;
  }
  return String((hash % 900000) + 100000);
}

function isTokenValid(venueCode, token) {
  if (!token) return true; // Static standee QR has no token.
  const currentBucket = Math.floor(Date.now() / 60000);
  return (
    token === generateRotatingToken(venueCode, currentBucket) ||
    token === generateRotatingToken(venueCode, currentBucket - 1)
  );
}

function randomRewardCode() {
  let body = '';
  for (let i = 0; i < 4; i++) {
    body += ALPHABET[Math.floor(Math.random() * ALPHABET.length)];
  }
  return `RWD-${body}`;
}

async function sendWhatsAppReply(to, text) {
  const token = process.env.WHATSAPP_TOKEN;
  const phoneNumberId = process.env.WHATSAPP_PHONE_NUMBER_ID;
  if (!token || !phoneNumberId) return;

  await fetch(
    `https://graph.facebook.com/v21.0/${phoneNumberId}/messages`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        messaging_product: 'whatsapp',
        to,
        text: { body: text },
      }),
    },
  );
}

exports.whatsappWebhook = onRequest(async (req, res) => {
  if (req.method === 'GET') {
    const mode = req.query['hub.mode'];
    const verifyToken = req.query['hub.verify_token'];
    const challenge = req.query['hub.challenge'];
    if (mode === 'subscribe' && verifyToken === process.env.WHATSAPP_VERIFY_TOKEN) {
      return res.status(200).send(challenge);
    }
    return res.sendStatus(403);
  }

  if (req.method !== 'POST') {
    return res.sendStatus(405);
  }

  try {
    const value = req.body?.entry?.[0]?.changes?.[0]?.value;
    const message = value?.messages?.[0];
    if (!message || message.type !== 'text') {
      return res.sendStatus(200);
    }

    const from = String(message.from || '').trim();
    const customerName =
      value?.contacts?.[0]?.profile?.name?.trim() || 'Guest';
    const bodyText = String(message.text?.body || '');

    // 1. Handle 1-5 star rating replies for the Google Review Shield.
    const ratingMatch = bodyText.trim().match(/^([1-5])(?:\s*⭐|\s*stars?)?(?:\s+(.+))?$/i);
    if (ratingMatch) {
      const rating = Number(ratingMatch[1]);
      const comment = (ratingMatch[2] || '').trim();
      const sessionSnap = await db.collection('whatsapp_sessions').doc(from).get();
      if (sessionSnap.exists) {
        const session = sessionSnap.data();
        const venueDoc = await db.collection('loyalty_venues').doc(session.venueId).get();
        if (venueDoc.exists) {
          const venue = venueDoc.data();
          if (rating >= 4 && venue.googleReviewUrl) {
            await sendWhatsAppReply(
              from,
              `Thanks for the ${rating}⭐ rating at ${venue.name}! Mind leaving a quick 10-second Google review?\n${venue.googleReviewUrl}`,
            );
          } else if (rating <= 3) {
            await venueDoc.ref.collection('alerts').add({
              id: `alert_${Date.now()}`,
              venueId: venue.id || venueDoc.id,
              customerPhone: from,
              customerName,
              rating,
              comment: comment || null,
              createdAt: new Date().toISOString(),
            });
            await sendWhatsAppReply(
              from,
              `Thanks for your honest feedback about ${venue.name}. We've shared this privately with the owner so we can make it right!`,
            );
          } else {
            await sendWhatsAppReply(from, `Thanks for the ${rating}⭐ rating at ${venue.name}!`);
          }
          return res.sendStatus(200);
        }
      }
    }

    const codeMatch = bodyText.match(/\b(VEN-[A-Z0-9]{4,8})\b/i);
    if (!codeMatch) {
      return res.sendStatus(200);
    }

    const venueCode = codeMatch[1].toUpperCase();
    const tokenMatch = bodyText.match(/Token:\s*(\d{6})/i);
    const providedToken = tokenMatch ? tokenMatch[1] : null;

    if (!isTokenValid(venueCode, providedToken)) {
      await sendWhatsAppReply(
        from,
        '⚠️ That screen QR expired. Please scan the live QR at the counter again.',
      );
      return res.sendStatus(200);
    }

    const venueSnap = await db
      .collection('loyalty_venues')
      .where('code', '==', venueCode)
      .limit(1)
      .get();

    if (venueSnap.empty) {
      await sendWhatsAppReply(from, `No venue found for ${venueCode}.`);
      return res.sendStatus(200);
    }

    const venueDoc = venueSnap.docs[0];
    const venue = venueDoc.data();
    const stampsRequired = Number(venue.stampsRequired || 5);
    const rewardTitle = venue.rewardTitle || 'Free Reward';

    const cardRef = venueDoc.ref.collection('cards').doc(from);
    const cardSnap = await cardRef.get();
    const nowIso = new Date().toISOString();

    let nextStamps = 1;
    let totalVisits = 1;
    let cycleStartedAt = nowIso;
    let visitHistory = [nowIso];
    let activeRedeemCode = null;
    let activeOfferLabel = null;
    let isStampReward = false;
    let redeemedCount = 0;

    if (cardSnap.exists) {
      const existing = cardSnap.data();
      const prevCycleStart = new Date(existing.cycleStartedAt || existing.lastVisitAt || nowIso);
      const cycleExpiry = new Date(prevCycleStart);
      cycleExpiry.setMonth(cycleExpiry.getMonth() + 3);
      const cycleExpired = new Date() >= cycleExpiry;

      nextStamps = cycleExpired ? 1 : Number(existing.stampsCount || 0) + 1;
      if (
        !cycleExpired &&
        venue.rolloverExtraStamps === false &&
        existing.isStampReward &&
        Number(existing.stampsCount || 0) >= stampsRequired
      ) {
        nextStamps = stampsRequired;
      }
      totalVisits = Number(existing.totalVisits || 0) + 1;
      const prevHistory = Array.isArray(existing.visitHistory)
        ? existing.visitHistory
        : existing.lastVisitAt
          ? [existing.lastVisitAt]
          : [];
      visitHistory = [...prevHistory, nowIso];
      cycleStartedAt =
        cycleExpired || Number(existing.stampsCount || 0) === 0
          ? nowIso
          : prevCycleStart.toISOString();
      redeemedCount = Number(existing.redeemedCount || 0);
      if (!(cycleExpired && existing.isStampReward)) {
        activeRedeemCode = existing.activeRedeemCode || null;
        activeOfferLabel = existing.activeOfferLabel || null;
        isStampReward = Boolean(existing.isStampReward);
      }
    }

    if (nextStamps >= stampsRequired && !activeRedeemCode) {
      activeRedeemCode = randomRewardCode();
      activeOfferLabel = rewardTitle;
      isStampReward = true;
    }

    const cycleStart = new Date(cycleStartedAt);
    const offerExpiresAt = activeRedeemCode
      ? new Date(
          cycleStart.getFullYear(),
          cycleStart.getMonth() + 3,
          cycleStart.getDate(),
          cycleStart.getHours(),
          cycleStart.getMinutes(),
        ).toISOString()
      : null;

    await cardRef.set(
      {
        id: cardSnap.exists ? cardSnap.id : `card_${from}`,
        venueId: venue.id || venueDoc.id,
        venueName: venue.name || 'Local Venue',
        venueCode,
        customerPhone: from,
        customerName,
        stampsCount: nextStamps,
        totalVisits,
        cycleStartedAt,
        lastVisitAt: nowIso,
        visitHistory,
        ...(activeRedeemCode ? { activeRedeemCode } : {}),
        ...(activeOfferLabel ? { activeOfferLabel } : {}),
        ...(offerExpiresAt ? { offerExpiresAt } : {}),
        isStampReward,
        redeemedCount,
      },
      { merge: true },
    );

    await db.collection('whatsapp_sessions').doc(from).set({
      venueId: venue.id || venueDoc.id,
      updatedAt: nowIso,
    });

    const stepsLeft = Math.max(0, stampsRequired - nextStamps);
    const stepWord = stepsLeft === 1 ? 'step' : 'steps';
    const baseReply = activeRedeemCode
      ? `🎉 Reward unlocked at ${venue.name}: ${activeOfferLabel}!\nShow counter code: *${activeRedeemCode}*`
      : `✅ Stamped at ${venue.name}! (${nextStamps}/${stampsRequired} stamps — ${stepsLeft} ${stepWord} away from ${rewardTitle})`;

    const reviewPrompt =
      totalVisits >= 2
        ? '\n\nQuick check: how was your visit today? Reply *1* to *5* ⭐'
        : '';

    await sendWhatsAppReply(from, baseReply + reviewPrompt);
    return res.sendStatus(200);
  } catch (err) {
    console.error('whatsappWebhook error:', err);
    return res.sendStatus(500);
  }
});
