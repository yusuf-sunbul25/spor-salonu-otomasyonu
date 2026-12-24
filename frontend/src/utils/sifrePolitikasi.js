// Parola politikası — backend'deki Services/SifrePolitikasi.cs ile aynı kurallar.
// Arayüz kuralları anlık gösterir; asıl denetim yine sunucuda yapılır (istemci atlatılabilir).

export const MIN_UZUNLUK = 10
export const MAX_UZUNLUK = 64

const YAYGIN = [
  'sifre', 'parola', 'password', 'passw', 'qwerty', 'asdf', 'zxcv', '123456', '654321', 'abc123',
  'admin', 'yonetici', 'kullanici', 'user', 'login', 'giris', 'welcome', 'iloveyou', 'letmein',
  'spor', 'salon', 'fitness', 'gym', 'ironpulse', 'uyelik',
  'galatasaray', 'fenerbahce', 'besiktas', 'trabzonspor', 'istanbul', 'ankara', 'izmir', 'turkiye',
  'seviyorum', 'sevgilim',
]
const SIRALAR = ['1234567890', 'qwertyuiop', 'asdfghjkl', 'zxcvbnm', 'abcdefghijklmnopqrstuvwxyz']

export function normalize(metin = '') {
  return String(metin)
    .toLocaleLowerCase('tr-TR')
    .replace(/ç/g, 'c').replace(/ğ/g, 'g').replace(/ı/g, 'i').replace(/ö/g, 'o')
    .replace(/ş/g, 's').replace(/ü/g, 'u').replace(/â/g, 'a').replace(/î/g, 'i').replace(/û/g, 'u')
}

const LEET = { 0: 'o', 1: 'i', '!': 'i', 3: 'e', 4: 'a', '@': 'a', 5: 's', $: 's', 7: 't', 9: 'g', '|': 'l' }
const leetCoz = (s) => [...s].map((c) => LEET[c] ?? c).join('')
const parcala = (metin) => normalize(metin).split(/\s+/).filter((p) => p.length >= 3)
const rakamlar = (metin) => String(metin ?? '').replace(/\D/g, '')
const pencereler = (s, n) => Array.from({ length: Math.max(0, s.length - n + 1) }, (_, i) => s.slice(i, i + n))
const iki = (n) => String(n).padStart(2, '0')

function ardisikVar(s) {
  return pencereler(s, 4).some((p) => {
    const ters = [...p].reverse().join('')
    return SIRALAR.some((sira) => sira.includes(p) || sira.includes(ters))
  })
}

/**
 * Her kural için { metin, gecti, uygulanabilir } döner.
 * baglam: { ad, soyad, email, tcNo, dogumTarihi ('yyyy-mm-dd'), telefon }
 */
export function sifreKurallari(sifre = '', baglam = {}) {
  const duz = normalize(sifre)
  const leet = leetCoz(duz)
  const icerir = (p) => p && (duz.includes(p) || leet.includes(p))

  const isim = [...parcala(baglam.ad), ...parcala(baglam.soyad)]
  const eposta = parcala(String(baglam.email ?? '').split('@')[0].replace(/[._-]/g, ' '))
  const tc = rakamlar(baglam.tcNo)
  let tel = rakamlar(baglam.telefon).replace(/^0+/, '')
  if (tel.startsWith('90') && tel.length > 10) tel = tel.slice(2)

  let dogumKaliplari = []
  if (baglam.dogumTarihi) {
    const [y, m, d] = String(baglam.dogumTarihi).slice(0, 10).split('-')
    if (y && m && d) {
      const yy = y.slice(2)
      dogumKaliplari = [y, `${iki(d)}${iki(m)}`, `${iki(m)}${iki(d)}`, `${iki(d)}${iki(m)}${yy}`, `${yy}${iki(m)}${iki(d)}`]
    }
  }

  return [
    { metin: `En az ${MIN_UZUNLUK} karakter`, gecti: sifre.length >= MIN_UZUNLUK && sifre.length <= MAX_UZUNLUK, uygulanabilir: true },
    { metin: 'Büyük ve küçük harf', gecti: /\p{Lu}/u.test(sifre) && /\p{Ll}/u.test(sifre), uygulanabilir: true },
    { metin: 'En az bir rakam', gecti: /\d/.test(sifre), uygulanabilir: true },
    { metin: 'En az bir özel karakter (! @ # $ % . - _)', gecti: /[^\p{L}\p{N}\s]/u.test(sifre), uygulanabilir: true },
    { metin: 'Boşluk içermez', gecti: !/\s/.test(sifre), uygulanabilir: true },
    { metin: 'Adınızı / soyadınızı içermez', gecti: !isim.some(icerir), uygulanabilir: isim.length > 0 },
    { metin: 'E-posta kullanıcı adınızı içermez', gecti: !eposta.some(icerir), uygulanabilir: eposta.length > 0 },
    { metin: 'TC kimlik no’dan art arda 3 hane içermez', gecti: !pencereler(tc, 3).some((p) => sifre.includes(p)), uygulanabilir: tc.length >= 3 },
    { metin: 'Doğum yılınızı / gün-ayınızı içermez', gecti: !dogumKaliplari.some((p) => sifre.includes(p)), uygulanabilir: dogumKaliplari.length > 0 },
    { metin: 'Telefon numaranızdan art arda 4 hane içermez', gecti: !pencereler(tel, 4).some((p) => sifre.includes(p)), uygulanabilir: tel.length >= 4 },
    { metin: 'Ardışık dizi içermez (1234, abcd, qwer)', gecti: !ardisikVar(duz), uygulanabilir: true },
    { metin: 'Aynı karakter 3 kez art arda yok (aaa, 111)', gecti: !/(.)\1\1/u.test(duz), uygulanabilir: true },
    { metin: 'Yaygın kelime içermez (şifre, parola, spor, salon...)', gecti: !YAYGIN.some(icerir), uygulanabilir: true },
  ]
}

export const sifreGecerli = (sifre, baglam) => sifreKurallari(sifre, baglam).every((k) => k.gecti)
