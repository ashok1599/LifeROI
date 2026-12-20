# time — WhatsApp Cloud API Auto-Stamping Webhook

Automatically logs `+1 stamp` in Cloud Firestore and replies to the customer on WhatsApp when they scan the counter QR and send the pre-filled check-in message.

## Setup
1. Create a Meta App with **WhatsApp** product enabled and get:
   - `WHATSAPP_TOKEN` (permanent system user token)
   - `WHATSAPP_PHONE_NUMBER_ID`
   - `WHATSAPP_VERIFY_TOKEN` (any secret string you choose)
2. Deploy to Firebase Functions:
   ```bash
   cd functions && npm install
   firebase functions:secrets:set WHATSAPP_TOKEN
   firebase deploy --only functions
   ```
3. Paste the deployed `whatsappWebhook` URL and `WHATSAPP_VERIFY_TOKEN` into **Meta Developer Console → WhatsApp → Configuration → Webhook**, and subscribe to **`messages`**.
4. Enter your bot's WhatsApp number in **`time` → Settings → Central Bot WhatsApp Number**.
