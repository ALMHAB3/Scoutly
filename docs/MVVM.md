# هيكلية التطبيق (MVVM)

كل ميزة في تطبيق Flutter مجلد واحد داخل `lib/features/` بثلاث طبقات. القسم النموذجي هو `lib/features/requests/`.

```
lib/features/requests/
  data/          TripRequestsRepository     يتصل بالخادم ويعيد النماذج
  view_models/   MyTripRequestsViewModel    حالة الشاشة وقراراتها
  views/         MyTripRequestsScreen       العرض فقط
```

الاتجاه واحد: `views` ← `view_models` ← `data` ← `ApiClient`.

## القواعد

| الطبقة | تفعل | لا تفعل |
|---|---|---|
| `data` | تعرف عناوين الخادم الخاصة بميزتها، وتستدعي `ApiClient`، وتعيد `ApiResult` | لا تحفظ حالة شاشة |
| `view_models` | تحفظ الحالة، وتتحقق من المدخلات، وتقرر الخطوة التالية | لا تعرف `BuildContext` ولا العناصر المرئية ولا الترجمة ولا الخادم |
| `views` | تعرض الحالة، وتنقل الضغطات إلى ViewModel، وتختار النص المترجم | لا تتصل بالخادم ولا تفتح المستودعات |

- يحرس `test/architecture_test.dart` هذه القواعد، ويفشل إذا خالفها قسم منقول أو قسم جديد.
- يعيد ViewModel سبب المشكلة (`FieldProblem.missing` مثلًا)، وتحوّله الشاشة إلى نص. أما رسائل الخادم فتصل مترجمة من `ApiResult.errorMessage`.
- تبقى `TextEditingController` و`GlobalKey<FormState>` في الشاشة. ويجوز `setState` لأمر مرئي بحت، مثل فتح قائمة أو إغلاقها.
- نافذة صغيرة تأخذ قيمة واحدة وتعيدها (مثل سبب الرفض أو إضافة شريك) تبقى عنصرًا مرئيًا بلا ViewModel، ويُرسل ViewModel الشاشة القيمة.
- النموذج الطويل يوضع في `SingleChildScrollView`، أو في عنصر واحد داخل `ListView`، ولا توزَّع حقوله على عناصر `ListView`: الحقول البعيدة لا تُبنى فلا تظهر أخطاؤها. تعرض `showMistakes` الأخطاء وتنتقل إلى أولها؛ انظر `CatalogEditor`.
- إذا احتاجت خطوة إلى فتح شاشة (كصفحة الدفع)، تمررها الشاشة إلى ViewModel دالةً؛ انظر `MyTripRequestsViewModel.pay`.
- النص المترجم الذي يجب أن يُحفظ أو يُرسل تمرره الشاشة إلى ViewModel قيمةً؛ انظر `OfferViewModel.toggleFavorite`.
- الصفحة ذات الأجزاء المستقلة تملك أكثر من ViewModel، ويُعاد رسم كل جزء وحده؛ انظر `HomeScreen`.

## الاتصال بالخادم

لا يتصل بالخادم إلا المستودعات: `data/` داخل كل ميزة، و`lib/core/data/` لما تشترك فيه أكثر من ميزة.

في `lib/core/api/`:

- `ApiClient`: الاتصال نفسه. تعيد `request` و`send` و`list` و`save` نتيجة `ApiResult` فيها رسالة الخطأ بلغة العميل، أما `http` فيرمي الخطأ لمن يحتاج إليه.
- `Session`: الحساب المسجل ورموزه على الجهاز. يضيف `SessionInterceptor` الرمز إلى كل طلب ويجدده عند انتهائه.
- `api_errors.dart`: تحويل أخطاء الخادم ورموزها إلى نص بلغة العميل. أضف الرمز الجديد في `serverErrorText`.
- `LatestRequest`: للبحث الذي لا يهم منه إلا آخر طلب.

يسجل `test/server/server_requests_test.dart` كل طلب يرسله التطبيق ونتيجته في `test/fixtures/server_requests.txt`. إذا أضفت طلبًا أو غيّرته، فأضفه إلى الاختبار، ثم شغّل الأمر الآتي وراجع الفروق في الملف:

```bash
flutter test test/server --update-goldens
```

## الأساس المشترك

في `lib/core/mvvm/`:

- `ViewModel`: مبني على `ChangeNotifier`، ويتجاهل الردود التي تصل بعد إغلاق الشاشة. تنقل `follow` تغيّرات البيانات المشتركة إلى الشاشة حتى تُغلق.
- `ListViewModel<T>`: قائمة تُقرأ من الخادم (تحميل، عناصر، خطأ، إعادة قراءة). `isLoading` للقراءة الأولى و`isReading` لكل قراءة، وتُعاد كتابة `load()` إذا احتاجت القائمة إلى أكثر من طلب.
- `ViewModelBuilder`: ينشئ ViewModel مع الشاشة ويغلقه معها.

## التحديث بسحب الشاشة

كل شاشة تعرض بيانات من الخادم تُحدَّث بسحبها إلى الأسفل:

- في ViewModel: ‏`Future<bool> refresh()` يعيد القراءة من دون شاشة تحميل. يبقى المعروض حتى يصل الرد، ويبقى أيضًا إذا لم يصل، وعندها تعيد الدالة `false`. وتأتي `refresh()` جاهزة في `ListViewModel`.
- في الشاشة: ‏`ScoutlyRefreshIndicator(onRefresh: viewModel.refresh, child: ...)`، وهو يخبر العميل إذا تعذّر التحديث. ضع حالة «لا توجد نتائج» وحالة الخطأ في `PullableState` لتُسحب مثل القائمة.
- الشاشة التي تحتاج إلى الموقع تعيد القراءة وحدها بعد أن يفعّله العميل: يتابع `LocationWatch` ذلك في ViewModel، وتستدعي `OnReturn` الدالة `lookAgain` عند العودة إلى التطبيق.
- الشاشة التي لا تُقرأ بياناتها من جديد (نموذج أو دفع أو خريطة) تُسجَّل مع سببها في `test/pull_to_refresh_test.dart`، وإلا فشل الاختبار.

## الحجز والدفع

في `lib/core/booking/`:

- `BookingDesk`: خطوات حجز السيارة والفندق والمعلم، وهي التحقق من التاريخ، ثم الدفع، ثم الحفظ، ثم الإشعار. تعيد `BookingOutcome`، وتعرض `showBookingProblem` سبب التوقف.
- `customerCharge`: المبلغ بعملة العميل مقرّبًا كما يُدفع.
- `paidRequest`: طلب يُنفَق فيه مبلغ مدفوع. يبقى المبلغ محفوظًا للعميل حتى ينجح الحجز.
- `BookingChanges`: يخبر «رحلاتي» بأن شيئًا حُجز أو أُلغي.
- `Checkout`: دالة صفحة الدفع. تصنعها الشاشة بـ`checkoutFrom(context)` وتمررها إلى ViewModel، وتستعمل الاختبارات `FakeCheckout` من `test/booking/fakes.dart`.

الدفع نفسه في `lib/features/payment/`:

- `startPayment`: تفتح صفحات الدفع وتعيد إيصال الخادم. وتشرح `unpaidMessage` و`bookingFailedMessage` سبب التوقف.
- `PaymentDesk`: خطوات الدفع، وهي دفعة سابقة لم تُستعمل، ثم وسيلة الدفع، ثم صفحة البوابة، ثم كلمة الخادم. لا تعتمد نتيجة الصفحة وحدها.
- صفحات الدفع: داخل التطبيق (`NativePaymentScreen`)، أو صفحة البوابة (`HostedPaymentScreen`، وعلى الويب `PaymentWaitScreen`)، أو المحاكاة (`SimulatedPaymentScreen`).

بعد نجاح الدفع يكتمل الحجز حتى لو أُغلقت الصفحة، وقبله لا يُدفع شيء ولا يبقى مقعد محجوز إذا غادر العميل.

## البيانات المشتركة بين الشاشات

- المفضلة والإشعارات وتنبيهات الأسعار مخازن واحدة للتطبيق كله (`FavoritesStore` مثلًا)، ومكانها `data/`. لا تفتحها الشاشة، بل يتابعها ViewModel بـ`follow`.
- الميزة التي لا شاشة لها (مثل `price_alerts`) فيها `data/` فقط، واسمها في `_dataOnly` داخل اختبار الهيكلية.
- العملة واللغة متحكمان عامّان في `lib/core/`، وتقرؤهما الشاشات مباشرة. وللتطبيق مظهر نهاري واحد (`AppTheme.lightTheme`).

## إضافة ميزة جديدة

1. اكتب اختبار ViewModel في `test/<الميزة>/` بمستودع بديل. انظر `test/requests/`.
2. أضف المستودع في `data/`، وأضف طلباته إلى `test/server/server_requests_test.dart`، ومرّره إلى ViewModel في المُنشئ بقيمة افتراضية:

   ```dart
   class TripNotesViewModel extends ListViewModel<TripNote> {
     TripNotesViewModel({TripNotesRepository notes = const TripNotesRepository()})
         : super(notes.mine);
   }
   ```

3. اعرضه في `views/`:

   ```dart
   ViewModelBuilder(
     create: () => TripNotesViewModel()..reload(),
     builder: (context, notes) => ...,
   )
   ```

إذا كان في الشاشة حقول كتابة، فاجعلها `StatefulWidget` تملك ViewModel وتغلقه في `dispose`؛ انظر `TripRequestScreen`.

## مراحل النقل

نُقلت كل الأقسام، فقائمة `_waiting` في `test/architecture_test.dart` فارغة. لا تضف إليها أسماء جديدة.

1. ✅ الأساس، وقسم الطلبات والدفع بعد الموافقة.
2. ✅ التأشيرات، ولوحة الأدمن، ولوحة الشريك.
3. ✅ الرئيسية والرحلات والحساب، ومعها الدخول والمفضلة والإشعارات وتنبيهات الأسعار وشاشات البداية.
4. ✅ الطيران والفنادق والسيارات والتوصيل والمعالم والأماكن القريبة والمحادثة.
5. ✅ تقسيم `ApiService` بين المستودعات، ونقل شاشات الدفع المشتركة.
