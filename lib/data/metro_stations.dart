import 'package:latlong2/latlong.dart';

/// Cairo Metro stations, lines 1, 2 and 3.
///
/// Coordinates: Transport for Cairo GTFS feed (CC BY-NC) for lines 1, 2 and
/// the original line-3 section, OpenStreetMap/Nominatim for newer stations,
/// and a few marked [approx] interpolated along the line corridor for the
/// 2024 line-3 extension. Edit here to fine-tune any station.
///
/// WARNING: the 15 line-3-extension stations marked "// approx" (Omar Ibn
/// El-Khattab through Adly Mansour) are interpolated positions, not surveyed
/// coordinates. Verify them against a real ride or official map before
/// relying on the proximity alarm at those stations.
class MetroStation {
  final String nameEn;
  final String nameAr;
  final List<int> lines;
  final LatLng location;

  const MetroStation({
    required this.nameEn,
    required this.nameAr,
    required this.lines,
    required this.location,
  });

  bool get isInterchange => lines.length > 1;
}

const cairoMetroStations = <MetroStation>[
  // ---------- Line 1 (Red): Helwan -> New El-Marg ----------
  MetroStation(nameEn: 'Helwan', nameAr: 'حلوان', lines: [1], location: LatLng(29.848824, 31.334252)),
  MetroStation(nameEn: 'Ain Helwan', nameAr: 'عين حلوان', lines: [1], location: LatLng(29.862604, 31.325026)),
  MetroStation(nameEn: 'Helwan University', nameAr: 'جامعة حلوان', lines: [1], location: LatLng(29.8694521, 31.3200045)),
  MetroStation(nameEn: 'Wadi Hof', nameAr: 'وادي حوف', lines: [1], location: LatLng(29.879053, 31.3134384)),
  MetroStation(nameEn: 'Hadayek Helwan', nameAr: 'حدائق حلوان', lines: [1], location: LatLng(29.897192, 31.30404)),
  MetroStation(nameEn: 'El-Maasara', nameAr: 'المعصرة', lines: [1], location: LatLng(29.9063622, 31.2995338)),
  MetroStation(nameEn: 'Tora El-Asmant', nameAr: 'طرة الأسمنت', lines: [1], location: LatLng(29.9259651, 31.2875497)),
  MetroStation(nameEn: 'Kozzika', nameAr: 'كوتسيكا', lines: [1], location: LatLng(29.9364531, 31.2814236)),
  MetroStation(nameEn: 'Tora El-Balad', nameAr: 'طرة البلد', lines: [1], location: LatLng(29.9467168, 31.2728834)),
  MetroStation(nameEn: 'Sakanat El-Maadi', nameAr: 'ثكنات المعادي', lines: [1], location: LatLng(29.9533078, 31.2629646)),
  MetroStation(nameEn: 'Maadi', nameAr: 'المعادي', lines: [1], location: LatLng(29.960298, 31.2577343)),
  MetroStation(nameEn: 'Hadayek El-Maadi', nameAr: 'حدائق المعادي', lines: [1], location: LatLng(29.9697833, 31.2508303)),
  MetroStation(nameEn: 'Dar El-Salam', nameAr: 'دار السلام', lines: [1], location: LatLng(29.9819859, 31.2420434)),
  MetroStation(nameEn: 'El-Zahraa', nameAr: 'الزهراء', lines: [1], location: LatLng(29.995539, 31.2312341)),
  MetroStation(nameEn: 'Mar Girgis', nameAr: 'مار جرجس', lines: [1], location: LatLng(30.0061683, 31.2295818)),
  MetroStation(nameEn: 'El-Malek El-Saleh', nameAr: 'الملك الصالح', lines: [1], location: LatLng(30.0177162, 31.2311751)),
  MetroStation(nameEn: 'Al-Sayeda Zeinab', nameAr: 'السيدة زينب', lines: [1], location: LatLng(30.02924, 31.235429)),
  MetroStation(nameEn: 'Saad Zaghloul', nameAr: 'سعد زغلول', lines: [1], location: LatLng(30.0356671, 31.2378216)),
  MetroStation(nameEn: 'Sadat', nameAr: 'السادات', lines: [1, 2], location: LatLng(30.043924, 31.23566)),
  MetroStation(nameEn: 'Nasser', nameAr: 'ناصر', lines: [1, 3], location: LatLng(30.0534568, 31.2386477)),
  MetroStation(nameEn: 'Orabi', nameAr: 'عرابي', lines: [1], location: LatLng(30.0570274, 31.2423062)),
  MetroStation(nameEn: 'Al-Shohadaa', nameAr: 'الشهداء', lines: [1, 2], location: LatLng(30.0616395, 31.246287)),
  MetroStation(nameEn: 'Ghamra', nameAr: 'غمرة', lines: [1], location: LatLng(30.0689315, 31.2646759)),
  MetroStation(nameEn: 'El-Demerdash', nameAr: 'الدمرداش', lines: [1], location: LatLng(30.0771948, 31.2778616)),
  MetroStation(nameEn: 'Manshiet El-Sadr', nameAr: 'منشية الصدر', lines: [1], location: LatLng(30.0819807, 31.2875497)),
  MetroStation(nameEn: 'Kobri El-Qobba', nameAr: 'كوبري القبة', lines: [1], location: LatLng(30.087198, 31.2941319)),
  MetroStation(nameEn: 'Hammamat El-Qobba', nameAr: 'حمامات القبة', lines: [1], location: LatLng(30.0911897, 31.2990081)),
  MetroStation(nameEn: 'Saray El-Qobba', nameAr: 'سراي القبة', lines: [1], location: LatLng(30.09772, 31.3044691)),
  MetroStation(nameEn: 'Hadayeq El-Zaitoun', nameAr: 'حدائق الزيتون', lines: [1], location: LatLng(30.1059577, 31.3103968)),
  MetroStation(nameEn: 'Helmeyet El-Zaitoun', nameAr: 'حلمية الزيتون', lines: [1], location: LatLng(30.1132481, 31.3139963)),
  MetroStation(nameEn: 'El-Matareyya', nameAr: 'المطرية', lines: [1], location: LatLng(30.1208952, 31.3137335)),
  MetroStation(nameEn: 'Ain Shams', nameAr: 'عين شمس', lines: [1], location: LatLng(30.1310007, 31.3191247)),
  MetroStation(nameEn: 'Ezbet El-Nakhl', nameAr: 'عزبة النخل', lines: [1], location: LatLng(30.1392217, 31.3246232)),
  MetroStation(nameEn: 'El-Marg', nameAr: 'المرج', lines: [1], location: LatLng(30.1521131, 31.3358134)),
  MetroStation(nameEn: 'New El-Marg', nameAr: 'المرج الجديدة', lines: [1], location: LatLng(30.163551, 31.338335)),

  // ---------- Line 2 (Blue): El-Mounib -> Shubra El-Kheima ----------
  MetroStation(nameEn: 'El-Mounib', nameAr: 'المنيب', lines: [2], location: LatLng(29.9810333, 31.2123084)),
  MetroStation(nameEn: 'Sakiat Mekky', nameAr: 'ساقية مكي', lines: [2], location: LatLng(29.9955669, 31.2084889)),
  MetroStation(nameEn: 'Omm El-Masryeen', nameAr: 'أم المصريين', lines: [2], location: LatLng(30.0059918, 31.2081348)),
  MetroStation(nameEn: 'Giza', nameAr: 'الجيزة', lines: [2], location: LatLng(30.0106557, 31.2070513)),
  MetroStation(nameEn: 'Faisal', nameAr: 'فيصل', lines: [2], location: LatLng(30.0174932, 31.2037468)),
  MetroStation(nameEn: 'Cairo University', nameAr: 'جامعة القاهرة', lines: [2, 3], location: LatLng(30.026151, 31.2008715)),
  MetroStation(nameEn: 'El Bohoth', nameAr: 'البحوث', lines: [2], location: LatLng(30.03584, 31.200255)),
  MetroStation(nameEn: 'Dokki', nameAr: 'الدقي', lines: [2], location: LatLng(30.0384665, 31.2122431)),
  MetroStation(nameEn: 'Opera', nameAr: 'الأوبرا', lines: [2], location: LatLng(30.0419317, 31.2249899)),
  MetroStation(nameEn: 'Mohamed Naguib', nameAr: 'محمد نجيب', lines: [2], location: LatLng(30.0453402, 31.2441516)),
  MetroStation(nameEn: 'Attaba', nameAr: 'العتبة', lines: [2, 3], location: LatLng(30.0523517, 31.2467963)),
  MetroStation(nameEn: 'Masarra', nameAr: 'مسرة', lines: [2], location: LatLng(30.0708952, 31.2451011)),
  MetroStation(nameEn: 'Rod El-Farag', nameAr: 'روض الفرج', lines: [2], location: LatLng(30.0805881, 31.2454015)),
  MetroStation(nameEn: 'St. Teresa', nameAr: 'سانت تريز', lines: [2], location: LatLng(30.0879569, 31.2454927)),
  MetroStation(nameEn: 'Khalafawy', nameAr: 'الخلفاوي', lines: [2], location: LatLng(30.0978453, 31.2449992)),
  MetroStation(nameEn: 'Mezallat', nameAr: 'المظلات', lines: [2], location: LatLng(30.1040735, 31.2455678)),
  MetroStation(nameEn: 'Kolleyyet El-Zeraa', nameAr: 'كلية الزراعة', lines: [2], location: LatLng(30.1136611, 31.2487543)),
  MetroStation(nameEn: 'Shubra El-Kheima', nameAr: 'شبرا الخيمة', lines: [2], location: LatLng(30.1225145, 31.244688)),

  // ---------- Line 3 (Green): Adly Mansour -> Kit Kat / Cairo University ----------
  MetroStation(nameEn: 'Adly Mansour', nameAr: 'عدلي منصور', lines: [3], location: LatLng(30.1464017, 31.4212712)),
  MetroStation(nameEn: 'El Haykestep', nameAr: 'الهايكستب', lines: [3], location: LatLng(30.1438828, 31.4048488)),
  MetroStation(nameEn: 'Omar Ibn El-Khattab', nameAr: 'عمر بن الخطاب', lines: [3], location: LatLng(30.1403, 31.3936)), // approx
  MetroStation(nameEn: 'Qobaa', nameAr: 'قباء', lines: [3], location: LatLng(30.1348, 31.3837)), // approx
  MetroStation(nameEn: 'Hesham Barakat', nameAr: 'هشام بركات', lines: [3], location: LatLng(30.1316, 31.3729)), // approx
  MetroStation(nameEn: 'El-Nozha', nameAr: 'النزهة', lines: [3], location: LatLng(30.1281171, 31.3605199)),
  MetroStation(nameEn: 'Nadi El-Shams', nameAr: 'نادي الشمس', lines: [3], location: LatLng(30.1223062, 31.3439721)),
  MetroStation(nameEn: 'Alf Maskan', nameAr: 'ألف مسكن', lines: [3], location: LatLng(30.1180729, 31.3398266)),
  MetroStation(nameEn: 'Heliopolis Square', nameAr: 'هليوبليس', lines: [3], location: LatLng(30.1079572, 31.3382227)),
  MetroStation(nameEn: 'Haroun', nameAr: 'هارون', lines: [3], location: LatLng(30.113, 31.341)), // approx
  MetroStation(nameEn: 'Al-Ahram', nameAr: 'الأهرام', lines: [3], location: LatLng(30.09183, 31.326345)),
  MetroStation(nameEn: 'Koleyet El-Banat', nameAr: 'كلية البنات', lines: [3], location: LatLng(30.084163, 31.329012)),
  MetroStation(nameEn: 'Stadium', nameAr: 'ستاد القاهرة', lines: [3], location: LatLng(30.072742, 31.317338)),
  MetroStation(nameEn: 'Fair Zone', nameAr: 'المعرض', lines: [3], location: LatLng(30.072963, 31.30063)),
  MetroStation(nameEn: 'Abbassia', nameAr: 'العباسية', lines: [3], location: LatLng(30.0697625, 31.2807798)),
  MetroStation(nameEn: 'Abdou Pasha', nameAr: 'عبده باشا', lines: [3], location: LatLng(30.064673, 31.274853)),
  MetroStation(nameEn: 'El Geish', nameAr: 'الجيش', lines: [3], location: LatLng(30.061716, 31.26696)),
  MetroStation(nameEn: 'Bab El Shaaria', nameAr: 'باب الشعرية', lines: [3], location: LatLng(30.0539026, 31.2560177)),
  MetroStation(nameEn: 'Maspero', nameAr: 'ماسبيرو', lines: [3], location: LatLng(30.0557, 31.2322)), // approx
  MetroStation(nameEn: 'Safaa Hegazy', nameAr: 'صفاء حجازي', lines: [3], location: LatLng(30.062404, 31.2225161)),
  MetroStation(nameEn: 'Kit Kat', nameAr: 'الكيت كات', lines: [3], location: LatLng(30.0558, 31.2124)), // approx
  MetroStation(nameEn: 'Sudan', nameAr: 'السودان', lines: [3], location: LatLng(30.0536, 31.2036)), // approx
  MetroStation(nameEn: 'Imbaba', nameAr: 'إمبابة', lines: [3], location: LatLng(30.0692, 31.2075)), // approx
  MetroStation(nameEn: 'El-Bohy', nameAr: 'البوهي', lines: [3], location: LatLng(30.0825, 31.2103)), // approx
  MetroStation(nameEn: 'El-Qawmia', nameAr: 'القومية العربية', lines: [3], location: LatLng(30.0933, 31.2089)), // approx
  MetroStation(nameEn: 'Ring Road', nameAr: 'الطريق الدائري', lines: [3], location: LatLng(30.0964, 31.1996)), // approx
  MetroStation(nameEn: 'Rod al-Farag Corridor', nameAr: 'محور روض الفرج', lines: [3], location: LatLng(30.1019, 31.1843)), // approx
  MetroStation(nameEn: 'Tawfikia', nameAr: 'التوفيقية', lines: [3], location: LatLng(30.0506, 31.2064)), // approx
  MetroStation(nameEn: 'Wadi El Nile', nameAr: 'وادي النيل', lines: [3], location: LatLng(30.0478, 31.2011)), // approx
  MetroStation(nameEn: 'Gamat El Dowal', nameAr: 'جامعة الدول العربية', lines: [3], location: LatLng(30.0436, 31.1986)), // approx
  MetroStation(nameEn: 'Boulak El Dakrour', nameAr: 'بولاق الدكرور', lines: [3], location: LatLng(30.0375445, 31.1955031)),
];

/// Badge colors per line (official map colors: 1 red, 2 blue, 3 green).
const cairoMetroLineColors = <int, int>{
  1: 0xFFD32F2F,
  2: 0xFF1565C0,
  3: 0xFF2E7D32,
};
