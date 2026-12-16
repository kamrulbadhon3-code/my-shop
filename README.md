# Shop App (Flutter + Firebase) — সেটআপ গাইড

এই অ্যাপে আছে: Sign up / Sign in (Gmail, Employee ID, Password), প্রোডাক্ট লিস্ট, সার্চ, ক্যাটাগরি,
Like, Cart, Checkout (Cash / bKash / Bank card), Bill, Order tracking, আর Admin panel
(অর্ডার, প্রোডাক্ট, ক্যাটাগরি, অ্যাপের নাম, লোগো, থিম রঙ, প্রোডাক্টের ব্যাকগ্রাউন্ড রঙ)।

## ধাপ ১: Firebase প্রজেক্ট (ফ্রি)

1. https://console.firebase.google.com এ গিয়ে নতুন প্রজেক্ট বানান।
2. **Build → Authentication → Sign-in method** এ **Email/Password** চালু করুন।
3. **Build → Firestore Database → Create database** (production mode) করুন।
4. Firestore এর **Rules** ট্যাবে `firestore.rules` ফাইলের লেখা পেস্ট করে Publish করুন।
   ফাইলে `admin@gmail.com` এর জায়গায় আপনার নিজের Gmail দিন।
5. **Project settings → Your apps → Add app → Android** চাপুন।
   Package name দিন: `com.myshop.shop_app`। বাকি ধাপ Skip করুন।
6. `google-services.json` ফাইল ডাউনলোড করে খুলুন। এর ভেতর থেকে ৪টা মান নিন:
   - `current_key` → apiKey
   - `mobilesdk_app_id` → appId
   - `project_number` → messagingSenderId
   - `project_id` → projectId

## ধাপ ২: কোডে মান বসান

`lib/firebase_options.dart` ফাইলে ওই ৪টা মান পেস্ট করুন, আর `adminEmails` এ আপনার Gmail দিন
(ধাপ ১.৪ এর Gmail এর সাথে একই হতে হবে)।

## ধাপ ৩: APK বানান (নিজের পিসিতে কিছু ইনস্টল ছাড়া)

1. GitHub এ একটা **Public** repository বানান এবং এই ফোল্ডারের সব ফাইল আপলোড করুন
   (`.github` ফোল্ডারসহ)।
2. **Actions** ট্যাবে `Build Android APK` চলবে (৫–১০ মিনিট)।
3. শেষ হলে **Releases** এ APK ফাইল পাবেন। ওই লিংক শেয়ার করলেই সবাই ডাউনলোড করে ইনস্টল করতে পারবে
   (ফোনে "Install from unknown sources" চালু করতে হবে)।

নিজের পিসিতে Flutter থাকলে: `flutter create --platforms=android --org com.myshop --project-name shop_app .`
তারপর `flutter run` বা `flutter build apk --release`।

## প্রথম ব্যবহার

1. অ্যাপে অ্যাডমিন Gmail দিয়ে Sign up করুন।
2. Home এর ওপরে অ্যাডমিন আইকন (বা Profile → Admin panel) থেকে ঢুকুন।
3. **Branding** এ নাম, লোগো, রঙ দিন → **Categories** বানান → **Products** যোগ করুন।

## জানা দরকার

- Bank card ফর্মটা ডেমো: আসল কার্ড চার্জ করতে payment gateway (যেমন SSLCommerz) লাগবে।
  অ্যাপ কার্ডের পুরো নম্বর সেভ করে না, শুধু শেষ ৪ ডিজিট অর্ডারে থাকে।
- bKash এ কাস্টমার টাকা পাঠিয়ে Transaction ID দেয়, অ্যাডমিন নিজে মিলিয়ে নেবেন।
- ফোনের আইকনের নাম ও ছবি build এর সময় ঠিক হয় (workflow এর `APP_NAME`); অ্যাপের ভেতরের নাম ও লোগো
  অ্যাডমিন যেকোনো সময় বদলাতে পারবে।
- প্রোডাক্ট ও লোগোর ছবি ছোট করে Firestore এ রাখা হয়, তাই Firebase Storage (বিল লাগে) দরকার নেই।
