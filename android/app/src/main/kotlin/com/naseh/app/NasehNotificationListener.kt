package com.naseh.app

import android.app.Notification
import android.content.Context
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.concurrent.thread

/**
 * Auto-capture: reads notifications from the SMS app and from bank / wallet apps, keeps only
 * money messages, and forwards them to the user's private link on the Naseh bot
 * (naseh_telegram_bot/worker.js POST /capture/{token}). Everything else never leaves the phone.
 * Android keeps this service running on its own once the user grants notification access.
 */
class NasehNotificationListener : NotificationListenerService() {

    companion object {
        private const val PREFS = "naseh_capture"
        private const val KEY_URL = "url"

        // Apps whose notifications may carry transactions. The default SMS app is added at runtime.
        private val MONEY_APP_HINTS = listOf(
            "instapay", "vodafone", "myservices", "fawry", "bybit", "binance", "bank", "cib", "nbe", "ahly",
            "banquemisr", "misr", "qnb", "hsbc", "telda", "valu", "etisalat", "orange", "wepay", "meeza", "aman",
        )
        private val SMS_APP_HINTS = listOf("messaging", "mms", "sms", "message")

        // Same idea as the bot's filters: an amount/currency must be there, codes never leave.
        private val MONEY = Regex("""(جنيه|ج\.م|جم\b|EGP|\bLE\b|USDT|USD|\$|دولار|رصيد|balance|تم خصم|تم إضافة|تم تحويل|استلام|debited|credited)""", RegexOption.IGNORE_CASE)
        private val DIGIT = Regex("""[0-9٠-٩]""")
        private val OTP = Regex("""(otp|one[- ]?time|verification|passcode|password|كود التحقق|رمز التحقق|كلمة السر|كلمة المرور|الرقم السري|رمز التفعيل|كود التفعيل|لا تشارك|do not share)""", RegexOption.IGNORE_CASE)

        fun saveUrl(context: Context, url: String?) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_URL, url ?: "").apply()
        }

        private val recent = LinkedHashMap<String, Long>()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return
        val n = sbn.notification ?: return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val pkg = sbn.packageName.lowercase()
        val defaultSms = Telephony.Sms.getDefaultSmsPackage(this)?.lowercase()
        val isSms = pkg == defaultSms || SMS_APP_HINTS.any { pkg.contains(it) }
        val isMoneyApp = MONEY_APP_HINTS.any { pkg.contains(it) }
        if (!isSms && !isMoneyApp) return

        val extras = n.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val body = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        val text = "$title\n$body".trim()
        if (text.length < 10 || !MONEY.containsMatchIn(text) || !DIGIT.containsMatchIn(text) || OTP.containsMatchIn(text)) return

        // The same notification is often posted again (updates, grouping): send each text once.
        val now = System.currentTimeMillis()
        synchronized(recent) {
            recent.entries.removeAll { now - it.value > 10 * 60 * 1000 }
            if (recent.containsKey(text)) return
            recent[text] = now
        }

        val url = getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_URL, "").orEmpty()
        if (url.isEmpty()) return
        thread {
            try {
                val conn = URL("$url?from=" + URLEncoder.encode(if (isSms) title else sbn.packageName, "UTF-8")).openConnection() as HttpURLConnection
                conn.requestMethod = "POST"
                conn.connectTimeout = 15000
                conn.readTimeout = 15000
                conn.doOutput = true
                conn.setRequestProperty("content-type", "text/plain; charset=utf-8")
                conn.outputStream.use { it.write(text.toByteArray(Charsets.UTF_8)) }
                conn.responseCode
                conn.disconnect()
            } catch (_: Exception) {
                // No connection right now: the bank message stays in the SMS app; nothing to retry here.
            }
        }
    }
}
