<a href="https://buymeacoffee.com/abdullaherturk" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

# WinBoot Studio

![Version](https://img.shields.io/badge/version-5.0-6366F1?style=for-the-badge)
![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?style=for-the-badge&logo=windows11&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![.NET Framework](https://img.shields.io/badge/.NET%20Framework-4.x-512BD4?style=for-the-badge&logo=dotnet&logoColor=white)
![Multi Language](https://img.shields.io/badge/multi-language-38BDF8?style=for-the-badge)

![Single file](https://img.shields.io/badge/single%20file-no%20install-4ADE80?style=for-the-badge)
![Secure Boot](https://img.shields.io/badge/Secure%20Boot-supported-4ADE80?style=for-the-badge)
![BIOS + UEFI](https://img.shields.io/badge/boot-BIOS%20%2B%20UEFI-818CF8?style=for-the-badge)
![Windows To Go](https://img.shields.io/badge/Windows%20To%20Go-supported-818CF8?style=for-the-badge)
![UEFI:NTFS](https://img.shields.io/badge/UEFI%3ANTFS-GPLv2%2B-FBBF24?style=for-the-badge)

**Windows Kurulum, WinPE ve Windows To Go için önyüklenebilir USB oluşturucu**

**Bootable USB creator for Windows Setup, WinPE and Windows To Go**

![WinBoot Studio](images/en_main.png)

## Download Link / İndirme Bağlantısı:

[![Release](https://img.shields.io/badge/Release-v5.0-6366F1.svg?style=flat)](https://github.com/abdullah-erturk/WinBoot-Studio/archive/refs/heads/main.zip)

> v1, v2, v3 ve v4 dosyaları [`old`](old) klasöründedir. / The v1, v2, v3 and v4 files are in the [`old`](old) folder.

<details>
<summary><b>🇹🇷 Türkçe</b></summary>

![WinBoot Studio](images/tr_main.png)

## Nedir?

WinBoot Studio, Windows kurulum ISO'larını, WinPE / kurtarma ISO'larını, tek başına WinPE `.wim` dosyalarını ve taşınabilir Windows'u (Windows To Go) USB belleğe yazan, tek dosyadan oluşan bir araçtır. Kurulum gerektirmez: `WinBoot-Studio.bat` dosyasını çalıştırmanız yeterlidir. Yönetici izni gerekir; yönetici olarak başlatılmazsa bu izni kendisi ister.

## Özellikler

- **Tek dosya:** Arayüz, dil dosyaları, `auto.cmd` ve UEFI:NTFS önyükleme imajı `WinBoot-Studio.bat` dosyasının içine gömülüdür. İnternet bağlantısı gerekmez.
- **Dört tür imaj:**
  - Windows kurulum ISO'su (Windows 7 / 8 / 10 / 11)
  - WinPE / önyüklenebilir ISO'lar (Hiren's, Strelec, kurtarma araçları vb.)
  - Tek başına WinPE `.wim` dosyaları (ISO gerekmez; Microsoft imzalı `\boot` ve `\efi` önyükleme dosyaları ile BIOS/UEFI BCD depoları sistemden otomatik oluşturulur. Yanlış seçimleri önlemek için Windows Kurulum `boot.wim` dosyaları ile harici klasör gerektiren paketlerin — ör. Strelec, Hiren's — WIM dosyaları tek başına kabul edilmez)
  - Çıkarılmış bir Windows kurulum klasörünün `\sources\` dizinindeki `install.wim` / `install.esd` *(tek başına kabul edilmez; program dosyanın ait olduğu kurulum klasörünün tamamını önyükleme dosyalarıyla birlikte açar)*
- **Klasörden kaynak:** ISO yerine açılmış bir ISO klasörü de seçilebilir (**Gözat...** düğmesinin yanındaki klasör düğmesi). Kendi klasör yapısı, önyükleyici dosyaları ve ayarlarıyla gelen ya da değiştirilmiş önyükleme ortamları (ör. Sergei Strelec) için kullanışlıdır. Ek ISO'lar da klasör olabilir.
- **Sürükle-bırak:** ISO dosyası, tek başına WinPE `.wim`, `install.wim` / `install.esd` ya da klasör pencereye sürüklenerek seçilir. Ek ISO/WIM pencereleri de sürüklenen dosyaları alır.
- **İmaj türü otomatik algılanır.** Program uygun modu ve bölüm yapısını kendisi seçer.
- **Üç bölüm yapısı**, üçü de Güvenli Önyükleme destekler:

  | Yapı | Açıklama |
  |---|---|
  | **Otomatik** (önerilen) | İmaja en uygun yapı seçilir. |
  | **FAT32 + NTFS** | Windows: önyükleme dosyaları gizli FAT32 bölüme, kurulum dosyaları NTFS bölüme yazılır (4 GB üstü `install.wim` desteklenir). WinPE: ISO FAT32 bölüme yazılır, kalan alan NTFS veri bölümü olur. |
  | **UEFI:NTFS** | Diskin sonunda küçük gizli bir UEFI:NTFS bölümü açılır, ISO'nun tamamı NTFS bölüme kopyalanır. 4 GB ve üstü dosya içeren imajlar için gereklidir. Rufus'tan farklı olarak ISO da otomatik yazılır. |

- **MBR veya GPT:** MBR hem BIOS hem UEFI'de, GPT yalnızca UEFI'de açılır.
- **Boş UEFI:NTFS sürücü:** İmaj seçmeden yalnızca önyükleme altyapısı hazırlanır: gizli UEFI:NTFS bölümü ve boş bir NTFS (ya da exFAT) bölümü. Kendi dosyalarınızı, önyükleme ortamlarınızı ve araçlarınızı sonradan bu bölüme kopyalarsınız. UEFI:NTFS, NTFS bölümündeki `\efi\boot\bootx64.efi` dosyasını başlatır. MBR seçildiğinde bölüm etkin yapılır ve `\bootmgr` dosyasını yükleyen BIOS önyükleme kodu da yazılır, böylece `bootmgr` kopyalandığında sürücü BIOS'ta da açılır.

  ![Boş UEFI:NTFS sürücü](images/tr_empty.png)
- **Windows To Go:** Windows 8 / 8.1 / 10 / 11 doğrudan USB'ye kurulur ve USB'den çalışır. Birden fazla sürüm varsa sürüm seçilir. Güncel Windows 11 sürümlerinde eski Windows 8 / 10 LTSC imajları hazırlanırken oluşabilen `bcdboot` hataları imajın kendi `bcdboot.exe` aracıyla otomatik olarak aşılır. Windows 7 / Vista, Windows To Go desteklemediği için işlem başlamadan önce uyarılır (önyüklenebilir kurulum USB'si olarak desteklenir).
- **Windows kurulum seçenekleri:**
  - Windows 11 TPM 2.0, Güvenli Önyükleme ve RAM gereksinimlerini kaldırma. Anahtarlar hem `boot.wim` içindeki kayıt defterine (DISM ile) hem de `AutoUnattend.xml` dosyasına yazılır. Yerinde yükseltme için `auto.cmd` eklenir.
  - Çevrimiçi Microsoft hesabı gereksinimini kaldırma. Kurulum yerel hesap adını ve parolayı kendisi sorar, böylece aynı USB farklı bilgisayarlarda farklı adlarla kullanılabilir.
  - Belirli bir adla yerel hesap oluşturma, bu bilgisayarın bölge ayarlarını kullanma, gizlilik sorularını atlama, BitLocker otomatik şifrelemesini kapatma.
  - Windows To Go'nun dahili disklere erişimini engelleme.
  - **Donanım sürücüsü ekleme:** Kurulumun diski göremediği yeni bilgisayarlar için (Intel RST / VMD, NVMe, ağ vb.) bir sürücü klasörü ya da **bu bilgisayarın sürücüleri** USB'deki `\$WinPEDriver$` klasörüne kopyalanır. Windows Kurulumu bunları kendisi yükler ("Sürücü yükle" adımı gerekmez) ve yeni Windows'a da kurar; hiçbir WIM dosyası değiştirilmez. Windows To Go'da sürücüler kurulan Windows'a DISM ile eklenir.
  - Kendi `AutoUnattend.xml` dosyanızı kullanma ya da **Oluştur...** ile uygulama içinden oluşturma (aşağıdaki AutoUnattend.xml oluşturucuya bakın).

  ![Windows kurulum seçenekleri](images/tr_options.png)
- **Ek ISO'lar (WinPE / Windows):** Önyüklenebilir disk modunda aynı USB'ye başka WinPE ISO'ları, tek başına WinPE `.wim` dosyaları ve Windows kurulum ISO'ları da eklenebilir (çoklu önyüklemeli USB). Her biri BIOS ve UEFI önyükleme menüsünde ayrı bir girdi olarak görünür.
  - Bir ISO'da birden fazla WinPE varsa (ör. Strelec'in WinPE 8 / 10 / 11 x86 / x64 sürümleri), menüye hangilerinin ekleneceği seçilir. Seçilmeyenlerin WIM dosyaları kopyalanmaz.
  - ISO'daki BIOS araçları (MemTest86+, Grub4Dos, MHDD, Victoria vb.) da BIOS önyükleme menüsüne eklenebilir.
  - Ana imajın menü adı, varsayılan girdi ve menü bekleme süresi (0–999 saniye) ayarlanabilir.
  - Birden fazla Windows kurulum ISO'su eklenebilir; her biri kendi `install.wim` / `install.esd` dosyasını kurar. Windows 11 gereksinim atlatma ve katılımsız kurulum seçenekleri bunlara da uygulanır.
  - Yalnızca Windows Önyükleme Yöneticisi ile açılan ISO'lar eklenebilir. Eski WinPE sürümleri Güvenli Önyükleme açıkken açılmayabilir.
  > ℹ️ Ek ISO'lar USB'nin **ana** önyükleme menüsüne eklenir. Bir ISO'nun kendi menüleri (ör. Strelec'te Grub4Dos'tan açılan Strelec menüsü) değiştirilmez; bu menülerde yalnızca o ISO'nun kendi girişleri görünür.

  ![Ek ISO'lar](images/tr_extras.png)

  ![Ek ISO girdileri](images/tr_extras_pick.png)

  ![Çoklu WinPE önyükleme menüsü](images/Sergei_Multi_WinPE.jpg)
- **USB → ISO:** WinBoot Studio ile hazırlanmış bir USB sürücüden (ek ISO'lar dahil) önyüklenebilir bir ISO dosyası oluşturulur. ISO, BIOS ve UEFI'de açılır. Windows To Go sürücülerinden ve hazırlandıktan sonra bölümleri değiştirilmiş sürücülerden ISO oluşturulamaz.

  ![USB sürücüden ISO oluştur](images/tr_usb2iso.png)
- **Araçlar menüsü:**
  - **Hazır USB'ye ISO/WIM ekleme / çıkarma:** WinBoot Studio ile hazırlanmış bir USB'ye, sürücüyü biçimlendirmeden yeni ISO veya tek başına WinPE `.wim` dosyaları eklenir ya da var olanlar çıkarılır. Pencerede ana imaj ve USB'deki ISO/WIM'ler önyükleme menüsündeki sırasıyla görünür:
    - X ile çıkarılacak ISO işaretlenir (geri alınabilir); oklarla menüdeki sıra değiştirilir.
    - USB'deki ISO'ların menü adları değiştirilebilir. Birden fazla girdisi olan ISO'larda girdinin geri kalanı korunur (ör. "Strelec - Win10" → "Sergei - Win10").
    - Varsayılan girdi ve menü bekleme süresi sonradan değiştirilebilir; pencere açılınca USB'deki mevcut değerler gösterilir.
    - Çıkarılan bir ISO'nun başka bir ISO'nun da kullandığı dosyaları silinmez.
    - v2 ile eklenen ISO'lar listede görünür ama çıkarılamaz (o sürüm kayıt tutmuyordu).

    ![ISO ekle / çıkar](images/tr_manage.png)
  - **Sürücüyü normale döndürme:** USB silinir ve tek bölümlü normal bir belleğe çevrilir (FAT32, exFAT ya da NTFS). FAT32, 2 TB'a kadar olan sürücülerde seçilebilir. Windows 32 GB'tan büyük birimleri FAT32 olarak biçimlendirmediği için bu boyutun üstünde FAT32'yi WinBoot Studio kendisi oluşturur (32 KB küme; veri alanı 1 MB sınırında başlar). Bu durumda başlamadan önce FAT32'de tek bir dosyanın 4 GB'tan büyük olamayacağı hatırlatılır; daha büyük dosyalar (ISO, video, `install.wim`) için exFAT ya da NTFS seçin.

    ![Sürücüyü normale döndür](images/tr_restore.png)
  - **AutoUnattend.xml oluşturucu:** Kendi `AutoUnattend.xml` dosyanızı uygulama içinden oluşturursunuz:
    - Bilgisayar adı, ürün anahtarı, saat dilimi, görüntüleme dili, klavye ve bölge biçimi.
    - Bilgisayar adında joker karakter kullanılabilir; böylece aynı USB ile kurulan her bilgisayar farklı bir ad alır:
      - `*` tek başına: adı Windows rastgele verir (`DESKTOP-XXXXXXX`).
      - `ARD-*`: sondaki tek `*` 5 rastgele rakam olur, ör. `ARD-48213`.
      - `ARD-***`: her `*` bir rakamdır, ör. `ARD-305`.
      - Ad harf, rakam ve `-` içerebilir, yalnızca rakamdan oluşamaz, rakamlarla birlikte en fazla 15 karakter olur. Ad kurulum sırasında verilir.
    - En fazla 3 yerel kullanıcı hesabı (parola Windows Kurulumu'nun kodladığı biçimde yazılır, düz metin olarak değil).
    - Disk 0'ın bölümlendirilmesi: kurulumda sorulsun, GPT (UEFI) ya da MBR (BIOS) olarak silinip kurulsun.
    - TPM / Güvenli Önyükleme / RAM denetimlerini kaldırma, gizlilik sorularını atlama, otomatik BitLocker'ı kapatma.
    - Microsoft hesabı gerektirmeme. Bu seçenek kurulumdan sonra Başlat menüsünde ve Ayarlar'da çıkan "Microsoft hesabınızla oturum açın / yedekleyin" hatırlatmalarını da kapatır.
    - Koyu tema, dosya uzantılarını gösterme. Koyu tema her yeni hesabın ilk oturumunda uygulanır; masaüstü açıldıktan kısa bir süre sonra görev çubuğu bir kez yenilenir.
    - Hazır gelen uygulamaları kaldırma. **Seç...** düğmesiyle açılan pencerede iki liste var:
      - Başlat'a sabitlenecekler (Edge, Dosya Gezgini, Ayarlar, Store, Fotoğraflar, Hesap Makinesi, Paint, Not Defteri, Ekran Alıntısı Aracı, Terminal): yalnızca işaretlenenler sabitlenir. WhatsApp, LinkedIn, Adobe Express gibi tanıtım kısayolları hiç gelmez.
      - Kaldırılacak uygulamalar (Solitaire, Xbox, Outlook, Teams, Copilot, Clipchamp, Haberler, Hava Durumu vb.): işaretlenenler her yeni hesap için kaldırılır.
    - Reklamları ve önerileri kapatma: Başlat menüsündeki önerilen uygulamalar, aramadaki Bing sonuçları ve arama öne çıkanları, kilit ekranı ipuçları, Dosya Gezgini'ndeki OneDrive reklamları, uygulamalardaki kişiselleştirilmiş reklamlar (reklam kimliği).
    - Masaüstünde gösterilecek simgeler: Bu bilgisayar, Kullanıcı dosyaları, Ağ, Denetim Masası (her biri ayrı seçilir).
    - Wi-Fi ağı: ağ adı ve şifre (WPA2; şifre boşsa şifresiz ağ). Profil kurulum sırasında tüm kullanıcılar için eklenir.
    - İlk oturum açılışında çalışacak komutlar (her satır bir komut). `winget install` komutları da yazılabilir, ör. `winget install --id 7zip.7zip -e`:
      - Program, winget kullanılabilir olana kadar bekler (en fazla 10 dakika); lisans ve kaynak sözleşmesi onayları kendiliğinden eklenir.
      - İnternet bağlantısı gerekir. Kurulum çıktısı `%TEMP%\wbs-winget.log` dosyasına yazılır.
    - Ayarlar bir dosyaya kaydedilip sonra yeniden yüklenebilir (parolalar kaydedilmez).

    ![AutoUnattend.xml oluşturucu](images/tr_unattend.png)

    ![Başlat menüsü ve uygulamalar](images/tr_apps.png)
  - **ISO sağlama toplamı:** Seçilen dosyanın (ISO, WIM vb.) MD5, SHA-1 ve SHA-256 değerleri tek okumada hesaplanır. Microsoft'un ya da ISO'yu yayınlayanın verdiği değer yapıştırılırsa hangi değerle eşleştiği ya da eşleşmediği gösterilir. Ana pencerede seçili ISO varsa pencere onunla açılır.
  - **Kapasite ve yazma testi:** USB sürücü silinir, yazılır ve geri okunur. Olduğundan büyük görünen sahte bellekleri ve yazılamayan alanları bulur. Her sektöre kendi konumu yazıldığı için, sonunu aşınca başa dönerek yazan sahte belleklerde gerçek kapasite de hesaplanır.
    - **Hızlı:** Sürücüye yayılmış en az 512 adet 1 MB'lık alan; birkaç dakika sürer, sahte belleklerin çoğunu bulur.
    - **Tam:** Her sektör; bozuk alanları da bulur ama uzun sürer (sürücüyü bir kez doldurma süresinin yaklaşık iki katı).
    - Test bitince sürücü yeniden biçimlendirilir (32 GB'a kadar FAT32, üstü exFAT). Sorun bulunursa yalnızca çalışan alan kadar bölüm oluşturulur. Arızalı sürücülerde arka arkaya 16 gerçek G/Ç (I/O) hatası alınırsa test erken sonlandırılır.
  - **Önyükleme menüsüne WinPE ekleme:** Bir WinPE WIM dosyası, WinPE ISO'su ya da açılmış ISO klasörü disk biçimlendirmeden Windows Önyükleme Yöneticisi'ne eklenir ve açılışta RAM'den başlatılır:
    - **Hangi menü:** bu bilgisayarın önyükleme menüsü ya da Windows olan başka bir diskin (Windows To Go sürücüsü, bağlı bir VHD) kendi menüsü seçilir. Başka bir diskte, o diskin EFI / sistem bölümündeki UEFI (`\EFI\Microsoft\Boot\BCD`) ve BIOS (`\Boot\BCD`) menülerine yazılır; harfi olmayan bu bölüm işlem süresince geçici bir harf alır. Dosyalar aynı diskteki bir bölüme kopyalanır, böylece WinPE o disk hangi bilgisayarda açılırsa açılsın menüde olur. O diskin menüsü metin (Legacy) görünümüne alınır: mavi grafik menüyü açılan Windows çizdiği için Windows To Go'nun ilk açılışında görünmeyebilir; siyah metin menüyü ise önyükleme yöneticisi Windows açılmadan önce kendisi gösterir. UEFI / BIOS önyüklemesi değişmez. Disk bu bilgisayara VHD olarak bağlıysa girdiler bu bilgisayardaki VHD dosyasını değil diskin kendi bölümünü gösterir; disk sanal makinede ya da başka bir bilgisayarda açıldığında da WinPE bulunur.
    - **DOS araçları (BIOS):** ISO'da Sergei Strelec'in DOS araçları varsa (`\SSTR\DOS\*.mbr` ve imajları: MemTest86+, MHDD, Victoria ve diğerleri), BIOS menüsünün Araçlar (Tools) bölümüne `menu.lst`'teki adlarıyla eklenir. Yalnızca BIOS'ta açıldıkları için UEFI menüsüne eklenmez.
    - **WIM:** seçilen bölümde `\WinBoot` klasörüne kopyalanır.
    - **ISO / klasör:** ISO'nun önyükleme menüsündeki WIM girdileri okunur; seçilen menüye (UEFI / BIOS, mimari) uyanlar listelenir ve eklenecekler seçilir. ISO'nun dosyaları bölümün köküne ISO'daki yerleriyle kopyalanır (örneğin `\SSTR`), kendi önyükleme dosyaları (`bootmgr`, `\boot`, `\efi`) ve seçilmeyen girdilerin WIM'leri hariç. Böylece WinPE açıldığında araç klasörlerini sürücülerde arayıp bulur (Sergei Strelec gibi).
    - ISO'da seçilen WIM'lerden başka dosya yoksa (yalnızca `\sources\boot.wim` olan sade bir WinPE ISO'su gibi) köke hiçbir şey konmaz; WIM'ler tek WIM gibi `\WinBoot` klasörüne kopyalanır. Köke kopyalama yalnızca ISO'da WinPE'nin aradığı başka klasörler varsa yapılır.
    - Kökte zaten bulunan ve WinBoot Studio tarafından konmamış dosyaların üzerine yazılmaz; böyle bir dosya varsa işlem başlamadan durur. Aynı ISO'dan daha önce eklenmiş dosyalar ise yeniden kopyalanmaz, ortak kullanılır.
    - Yalnızca önyükleme yöneticisinin okuyabildiği bölümler listelenir: bu bilgisayarın menüsü için iç diskteki, başka bir diskin menüsü için o diskteki NTFS / FAT32 bölümleri. BitLocker ile şifreli bölümler listelenmez.
    - WIM'in önyükleme imajı ve mimarisi denetlenir: `install.wim` gibi açılamayan WIM'ler ve menüye uymayan mimariler (örneğin UEFI'de 32 bit) kabul edilmez. Windows Kurulum ISO'ları desteklenmez (sabit diskten açılınca kurulum `install.wim` dosyasını bulamaz).
    - Menüdeki ad ve bekleme süresi seçilebilir. Önyükleme menüsü (BCD) her değişiklikten önce `ProgramData\WinBoot Studio` klasörüne yedeklenir.
    - Her eklemenin girdileri ve kopyaladığı dosyalar, gizli `\WinBoot` klasöründeki bir kayıt dosyasına yazılır. Eklenenler aynı pencerede listelenir ve kaldırılabilir: girdileri ve yalnızca onun için kopyalanan dosyalar silinir; başka bir eklemenin de kullandığı dosyalar kalır. Bu dosyaları elle silmeyin ya da taşımayın.

    > ⚠️ ISO / klasör desteği, açıldığında kendi klasörlerini sürücülerde arayan WinPE'ler içindir (Sergei Strelec gibi). Dosyalarını yalnızca kendi önyükleme ortamında (CD / USB) bekleyen ya da önyükleme menüsü Windows Önyükleme Yöneticisi ile WIM açmayan (yalnızca Grub4Dos / Syslinux kullanan) ISO'lar bu yolla çalışmaz.

    ![Önyükleme menüsüne WinPE ekleme](images/tr_peboot.png)
- **Virüsten koruma engeli:** Bazı WinPE ISO'larındaki araçlar (parola sıfırlama, uzak masaüstü vb.) virüs koruma programı tarafından engellenebilir. Bu dosyalar atlanıp günlüğe yazılır ve işlem devam eder; sonunda kaç dosyanın atlandığı bildirilir. Sürücü yine hazırlanır, yalnızca o araçlar eksik olur.
- **Güvenlik:** Sistem ve önyükleme diskleri hiçbir zaman listelenmez. Yazmaya başlamadan önce silinecek disk ve tüm bölümleri gösterilir. Seçilen ISO dosyası hedef USB'nin kendisinde duruyorsa işlem başlatılmaz (USB silinince ISO da silineceği için). Ayrıca `WinBoot-Studio.bat` her açılışta kendi gövdesinin **SHA-256 bütünlük denetimini** yapar; dosya yanlışlıkla değiştirilmiş veya bozulmuşsa hiçbir işlem başlatmadan uyarı verip durur.
- **Kullanım kolaylığı:** USB takılıp çıkarıldığında liste kendiliğinden yenilenir. İlerleme, kalan süre, iptal ve kaydedilebilir bir günlük penceresi vardır.
- **Açık ve koyu tema:** Sağ üstteki güneş / ay simgesiyle tema değiştirilir; seçim bir sonraki açılışta da kullanılır.

  ![Açık tema](images/tr_main_light.png)
- **Çoklu dil:** Türkçe, İngilizce, Almanca, Fransızca, İspanyolca, İtalyanca, Felemenkçe, Rusça, Ukraynaca, Macarca, Korece ve Geleneksel Çince hazır; yeni diller kolayca eklenebilir (aşağıya bakın).

## Karşılaştırma

| Özellik | WinBoot Studio v5 | Rufus | balenaEtcher |
| :--- | :---: | :---: | :---: |
| **Platform** | Windows 10 / 11 | Windows 8+ | Windows, macOS, Linux |
| **Dağıtım / boyut** | ~1,5 MB tek `.bat` (kurulumsuz) | ~1,5 MB tek `.exe` (yerel C) | ~150 MB+ (Electron) |
| **Windows Kurulum USB (4 GB+ WIM & Secure Boot)** | ✅ | ✅ | ❌ |
| **Windows 11 gereksinim atlatma (TPM / RAM / MSA)** | ✅ | ✅ | ❌ |
| **Windows To Go** | ✅ | ✅ | ❌ |
| **Çoklu önyüklemeli USB (birden fazla Windows / WinPE)** | ✅ | ❌ | ❌ |
| **Hazır USB'ye biçimlendirmeden ISO/WIM ekle / çıkar** | ✅ | ❌ | ❌ |
| **Tek başına WinPE `.wim` ve açılmış ISO klasörü** | ✅ | ❌ | ❌ |
| **Yerleşik `AutoUnattend.xml` oluşturucu** *(uygulamalar, Wi-Fi, `winget`, tema)* | ✅ | ❌ *(temel seçenekler)* | ❌ |
| **Sürücü entegrasyonu** *(`\$WinPEDriver$` / bu PC'nin sürücüleri)* | ✅ | ❌ | ❌ |
| **USB → önyüklenebilir ISO oluşturma** | ✅ | ❌ *(yalnızca disk imajı)* | ❌ |
| **PC / VHD önyükleme menüsüne (BCD) WinPE ekleme** | ✅ | ❌ | ❌ |
| **32 GB üstü FAT32 biçimlendirme** | ✅ *(2 TB'a kadar)* | ✅ | ❌ |
| **USB kapasite / yazma testi & sağlama toplamı** | ✅ *(Hızlı / Tam + MD5/SHA)* | ✅ *(Kötü blok + MD5/SHA)* | ⚠️ *(yalnızca yazma doğrulaması)* |
| **Linux ISO, FreeDOS ve DD / `.img` ham yazma** | ❌ | ✅ | ✅ |
| **Aynı anda birden fazla sürücüye yazma** | ❌ | ❌ | ✅ |
| **Reklam / telemetri yok** | ✅ | ✅ | ❌ |

> **Özet:** **WinBoot Studio**, tamamen Windows Kurulum, WinPE ve Windows To Go iş akışlarına odaklanır (çoklu önyükleme, tek başına `.wim`, sürücü ve `AutoUnattend.xml`, USB → ISO, BCD WinPE). **Rufus**, tek-imaj Windows ve Linux/DD yazımı için en hızlı yerel C aracıdır. **balenaEtcher** ise Linux ve Raspberry Pi / SD kart `.img` dosyaları için çok platformlu bir ham imaj yazıcısıdır.

## Kullanım

1. USB belleği takın ve `WinBoot-Studio.bat` dosyasını çalıştırın.
2. **Gözat...** ile ISO'yu, tek başına WinPE `.wim` dosyasını (ya da `install.wim` / `install.esd`) seçin, klasör düğmesiyle açılmış bir ISO klasörü seçin ya da dosyayı pencereye sürükleyin. İmaj olmadan hazırlamak için **Boş UEFI:NTFS sürücü (imaj olmadan)** seçeneğini açın.
3. **Hedef aygıt** listesinden USB'yi seçin. USB sabit diskler ve VHD/VHDX diskler ilgili anahtar açılınca listelenir.
4. **Mod**, **Bölüm yapısı**, **Bölüm düzeni** ve diğer seçenekleri belirleyin. Emin değilseniz Otomatik ve MBR uygundur.
5. İsterseniz **Ek ISO'lar (WinPE / Windows)** ile aynı USB'ye başka ISO veya WinPE `.wim` dosyaları ekleyin.
6. **BAŞLAT** düğmesine basın, Windows kurulum seçeneklerini işaretleyin ve silme uyarısını onaylayın.
7. Hazırlanan USB'nin ISO kopyası için **USB → ISO** düğmesini kullanın (isteğe bağlı).
8. Hazır bir USB'deki ISO/WIM'leri değiştirmek, USB'yi normale döndürmek ya da `AutoUnattend.xml` oluşturmak için **Araçlar** menüsünü kullanın.

> ⚠️ Seçilen diskteki **tüm bölümler ve veriler silinir.** (ISO/WIM ekleme / çıkarma sürücüyü silmez.)

Sürüm geçmişi için [CHANGELOG.md](CHANGELOG.md) dosyasına bakın.

## Gereksinimler

- Windows 10 veya Windows 11
- Yönetici izni
- Windows PowerShell 5.1 ve .NET Framework 4.x (Windows ile birlikte gelir)

## `src` klasörü (geliştiriciler ve çevirmenler için)

`WinBoot-Studio.bat` **üretilmiş bir dosyadır**; doğrudan düzenlenmez. Program `src` klasöründeki parçalardan `src\build.ps1` ile derlenir. Kullanıcıların yalnızca `WinBoot-Studio.bat` dosyasına ihtiyacı vardır; `src` klasörü çalışmak için gerekli değildir.

| Dosya / klasör | İçerik |
|---|---|
| `launcher.bat` | Dosyanın başındaki .bat satırları (betiği PowerShell ile başlatır) |
| `app.ps1` | Programın kendisi: pencere mantığı, disk işlemleri, otomatik kurulum dosyaları |
| `ui.cs` | Koyu tema ve arayüz denetimleri (C#; program açılırken bellekte derlenir) |
| `lang\*.ini` | Dil dosyaları, her dil için bir dosya (`en.ini` temel dildir) |
| `data\auto.cmd` | Windows 11 yerinde yükseltme yardımcısı |
| `data\uefi-ntfs.img` | UEFI:NTFS önyükleme bölümü imajı (değiştirilmemiş kopya) |
| `build.ps1` | Parçaları birleştirip `..\WinBoot-Studio.bat` dosyasını yazar |
| `drag-drop_build.ps1.bat` | Çift tıklayınca derlemeyi başlatır |

### Derleme

`src\drag-drop_build.ps1.bat` dosyasına çift tıklayın ya da:

```powershell
powershell -ExecutionPolicy Bypass -File src\build.ps1
```

Derleme betiği şunları denetler: eksik çeviriler (İngilizce kullanılır ve listelenir), çeviride unutulan `{0}` yer tutucuları, bilinmeyen veya iki kez yazılmış anahtarlar, `uefi-ntfs.img` dosyasının SHA-256 değeri, sonucun PowerShell sözdizimi ve açılış bütünlük denetimi için betik gövdesinin SHA-256 özeti. Hata varsa dosya yazılmaz.

### Yeni dil eklemek

1. `src\lang\en.ini` dosyasını `pl.ini`, `pt-br.ini` gibi bir dil koduyla kopyalayın.
2. Yalnızca `=` işaretinden sonraki değerleri çevirin; `langName` değerine dilin adını yazın.
3. Derlemeyi çalıştırın. Yeni dil, dil menüsüne kendiliğinden eklenir; Windows'un görüntüleme dili o dilse program açılışta onu seçer.

Kurallar her `.ini` dosyasının başında yazılıdır: `\n` yeni satırdır, başında veya sonunda boşluk kalması gereken değer `"çift tırnak"` içine alınır, çok satırlı metinler `<<<` ile `>>>` arasına yazılır.

## Teşekkür ve lisanslar

- **UEFI:NTFS** © Pete Batard, GPLv2 veya sonrası: <https://github.com/pbatard/uefi-ntfs>. İmaj [Rufus](https://github.com/pbatard/rufus/tree/master/res/uefi) deposundan değiştirilmeden alınmıştır.
- **auto.cmd:** AveYo / lzw29107 ([MediaCreationTool.bat](https://github.com/lzw29107/MediaCreationTool.bat))
- **Çalışmalarından faydalanılan kişiler:** @rpo, @freddie-o, @BAU & @abbodi1406, @mustafa-gotr (bensuslu11)
- **Çeviriler:** Korece [VenusGirl](https://github.com/VenusGirl), İtalyanca [garf02](https://github.com/garf02)

</details>

<details>
<summary><b>🇬🇧 English</b></summary>

![WinBoot Studio](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_main.png)

## What is it?

WinBoot Studio is a single-file tool that writes Windows Setup ISOs, WinPE / rescue ISOs, standalone WinPE `.wim` files and portable Windows (Windows To Go) to a USB drive. Nothing to install: just run `WinBoot-Studio.bat`. It needs administrator rights and asks for them by itself.

## Features

- **Single file:** the user interface, the language files, `auto.cmd` and the UEFI:NTFS boot image are all embedded in `WinBoot-Studio.bat`. No internet connection is needed.
- **Four kinds of images:**
  - Windows Setup ISOs (Windows 7 / 8 / 10 / 11)
  - WinPE / bootable ISOs (Hiren's, Strelec, rescue tools, ...)
  - Standalone WinPE `.wim` files (no ISO needed; Microsoft-signed `\boot` and `\efi` boot files and BIOS/UEFI BCD stores are synthesized automatically from the host Windows. To prevent mistakes, Windows Setup `boot.wim` files and WIMs belonging to multi-folder toolkits such as Strelec or Hiren's are refused as standalone WIMs)
  - `install.wim` / `install.esd` inside the `\sources\` folder of an extracted Windows Setup directory *(not accepted standalone; the app opens the entire parent setup folder with its boot files)*
- **Folder sources:** an extracted ISO folder can be used instead of an ISO (the folder button next to **Browse...**). Useful for boot environments that come with their own folder structure, boot loader files and configuration, or that were modified (e.g. Sergei Strelec). Extra ISOs can be folders too.
- **Drag and drop:** drop an ISO, standalone WinPE `.wim`, `install.wim` / `install.esd` or a folder on the window to choose it. The extra ISO/WIM windows take dropped files as well.
- **The image type is detected automatically,** and the program picks a suitable mode and partition layout.
- **Three partition layouts**, all of them work with Secure Boot:

  | Layout | Description |
  |---|---|
  | **Automatic** (recommended) | The best layout for the image is chosen. |
  | **FAT32 + NTFS** | Windows: boot files on a hidden FAT32 partition, setup files on NTFS (`install.wim` over 4 GB is supported). WinPE: the ISO goes to FAT32, the rest of the drive becomes an NTFS data partition. |
  | **UEFI:NTFS** | A small hidden UEFI:NTFS partition at the end of the drive, the whole ISO is copied to NTFS. Needed for images with files of 4 GB or more. Unlike Rufus, the ISO is written automatically too. |

- **MBR or GPT:** MBR boots on BIOS and UEFI, GPT on UEFI only.
- **Empty UEFI:NTFS drive:** prepares only the boot structure, without an image: the hidden UEFI:NTFS partition and an empty NTFS (or exFAT) partition. You copy your own files, boot environments and tools to it afterwards. UEFI:NTFS starts `\efi\boot\bootx64.efi` on the NTFS partition. With MBR the partition is made active and BIOS boot code that loads `\bootmgr` is written too, so the drive also boots on BIOS once `bootmgr` is copied there.

  ![Empty UEFI:NTFS drive](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_empty.png)
- **Windows To Go:** Windows 8 / 8.1 / 10 / 11 is installed straight to the USB drive and runs from it. When the image has several editions, you choose one. `bcdboot` failures that can occur when writing older Windows 8 / 10 LTSC images on newer Windows 11 builds are handled automatically by retrying with the image's own `bcdboot.exe`. Windows 7 / Vista does not support Windows To Go and is refused upfront (still supported for bootable Setup USBs).
- **Windows setup options:**
  - Remove the Windows 11 TPM 2.0, Secure Boot and RAM requirements. The keys are written both into the registry inside `boot.wim` (with DISM) and into `AutoUnattend.xml`. `auto.cmd` is added for in-place upgrades.
  - Remove the online Microsoft account requirement. Windows Setup asks for the local account name and password itself, so the same USB drive can be used on different PCs with different names.
  - Create a local account with a given name, use this PC's regional settings, skip the privacy questions, turn off BitLocker automatic device encryption.
  - Prevent Windows To Go from accessing internal disks.
  - **Add drivers:** for new PCs where Windows Setup can not see the disk (Intel RST / VMD, NVMe, network, ...), a driver folder or the **drivers of this PC** are copied to `\$WinPEDriver$` on the USB drive. Windows Setup loads them by itself (no "Load driver" step) and installs them into the new Windows too; no WIM file is changed. For Windows To Go the drivers are added to the installed Windows with DISM.
  - Use your own `AutoUnattend.xml`, or make one inside the app with **Create...** (see the AutoUnattend.xml builder below).

  ![Windows setup options](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_options.png)
- **Extra ISOs (WinPE / Windows):** in Bootable disk mode, more WinPE ISOs, standalone WinPE `.wim` files and Windows Setup ISOs can be put on the same USB drive (multiboot USB). Each one gets its own entry in the BIOS and UEFI boot menu.
  - When an ISO holds several WinPEs (e.g. Strelec's WinPE 8 / 10 / 11 x86 / x64), you choose which of them go to the menu. The WIM files of the others are not copied.
  - The ISO's BIOS tools (MemTest86+, Grub4Dos, MHDD, Victoria, ...) can be added to the BIOS boot menu too.
  - The main image's menu name, the default entry and the menu timeout (0–999 seconds) can be set.
  - Several Windows Setup ISOs can be added; each one installs its own `install.wim` / `install.esd`. The Windows 11 requirement bypass and unattended setup options apply to them as well.
  - Only ISOs that start with the Windows Boot Manager can be added. Old WinPE versions may not start with Secure Boot on.
  > ℹ️ Extra ISOs are added to the drive's **main** boot menu. An ISO's own menus (e.g. the Strelec menu opened from Grub4Dos) are left unchanged, so they only show that ISO's own entries.

  ![Extra ISOs](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_extras.png)

  ![Extra ISO entries](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_extras_pick.png)

  ![Multi-WinPE boot menu](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/Sergei_Multi_WinPE.jpg)
- **USB → ISO:** makes a bootable ISO file from a USB drive prepared with WinBoot Studio (extra ISOs included). The ISO boots on BIOS and UEFI. Windows To Go drives, and drives whose partitions were changed after they were made, cannot be turned into an ISO.

  ![Create an ISO from a USB drive](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_usb2iso.png)
- **Tools menu:**
  - **Add / remove ISO/WIM on a prepared USB drive:** new ISOs or standalone WinPE `.wim` files can be added to a drive made with WinBoot Studio, or existing ones removed, without formatting it. The window lists the main image and the drive's ISOs/WIMs in boot menu order:
    - X marks an ISO to be removed (it can be undone); the arrows change the order in the menu.
    - The menu names of the ISOs on the drive can be changed. For ISOs with several entries the rest of the entry name is kept (e.g. "Strelec - Win10" → "Sergei - Win10").
    - The default entry and the menu timeout can be changed afterwards; the window shows the drive's current values.
    - Files of a removed ISO that another ISO also uses are kept.
    - ISOs added with v2 are listed but can not be removed (that version kept no record of them).

    ![Add / remove ISOs](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_manage.png)
  - **Restore a USB drive:** erases the drive and makes it a normal drive with one partition (FAT32, exFAT or NTFS). FAT32 can be chosen for drives up to 2 TB. Windows does not format volumes over 32 GB as FAT32, so above that size WinBoot Studio writes the FAT32 file system itself (32 KB clusters; the data area starts on a 1 MB boundary). In that case you are reminded before it starts that a single file on FAT32 cannot be larger than 4 GB; choose exFAT or NTFS for larger files (ISOs, videos, `install.wim`).

    ![Restore the drive](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_restore.png)
  - **AutoUnattend.xml builder:** make your own `AutoUnattend.xml` inside the app:
    - Computer name, product key, time zone, display language, keyboard and region format.
    - The computer name can contain wildcards, so every PC installed from the same USB drive gets a different name:
      - `*` on its own: Windows picks a random name (`DESKTOP-XXXXXXX`).
      - `ARD-*`: a single trailing `*` becomes 5 random digits, e.g. `ARD-48213`.
      - `ARD-***`: each `*` is one digit, e.g. `ARD-305`.
      - The name may contain letters, digits and `-`, can not be digits only, and is at most 15 characters including the digits. The name is set during setup.
    - Up to 3 local user accounts (the password is written the way Windows Setup encodes it, not as plain text).
    - Partitioning of disk 0: ask during setup, or erase it and install as GPT (UEFI) or MBR (BIOS).
    - Remove the TPM / Secure Boot / RAM checks, skip the privacy questions, turn off automatic BitLocker.
    - No Microsoft account needed. This also turns off the "sign in with / back up to your Microsoft account" reminders in Start and Settings after setup.
    - Dark theme, show file name extensions. The dark theme is applied at the first sign-in of every new account; shortly after the desktop appears the taskbar refreshes once.
    - Remove built-in apps. The **Choose...** button opens a window with two lists:
      - Pinned to Start (Edge, File Explorer, Settings, Store, Photos, Calculator, Paint, Notepad, Snipping Tool, Terminal): only the checked ones are pinned. Promoted shortcuts such as WhatsApp, LinkedIn and Adobe Express never appear.
      - Apps to remove (Solitaire, Xbox, Outlook, Teams, Copilot, Clipchamp, News, Weather, ...): the checked ones are removed for every new account.
    - Turn off ads and suggestions: recommended apps in Start, Bing results and search highlights in search, lock screen tips, OneDrive ads in File Explorer, personalized ads in apps (advertising ID).
    - Desktop icons to show: This PC, User's files, Network, Control Panel (each one chosen separately).
    - Wi-Fi network: name and password (WPA2; an open network when the password is empty). The profile is added for all users during setup.
    - Commands to run at the first sign-in (one command per line). `winget install` commands work too, e.g. `winget install --id 7zip.7zip -e`:
      - The program waits until winget is available (up to 10 minutes); the package and source agreement flags are added by itself.
      - An internet connection is needed. The install output is written to `%TEMP%\wbs-winget.log`.
    - The settings can be saved to a file and loaded again later (passwords are not saved).

    ![AutoUnattend.xml builder](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_unattend.png)

    ![Start menu and apps](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_apps.png)
  - **ISO checksum:** MD5, SHA-1 and SHA-256 of the selected file (ISO, WIM, ...) are calculated in one read. Paste the value published by Microsoft or by whoever made the ISO, and the window shows which one it matches, or that it does not match. When an ISO is selected in the main window, the window opens with it.
  - **Capacity and write test:** the USB drive is erased, written and read back. It finds drives that show more space than they have, and areas that can not be written. Every sector gets its own position written into it, so for a fake drive that writes past its real end over its beginning, the real capacity is worked out too.
    - **Quick:** at least 512 places of 1 MB spread over the drive; takes a few minutes and finds most fake drives.
    - **Full:** every sector; also finds bad areas, but takes long (about twice the time it takes to fill the drive once).
    - After the test the drive is formatted again (FAT32 up to 32 GB, exFAT above). If a problem is found, the partition only covers the part that works. On failing drives, the test stops early after 16 consecutive real I/O errors.
  - **WinPE in the boot menu:** a WinPE WIM, a WinPE ISO or an extracted ISO folder is added to the Windows Boot Manager without formatting any disk, and started in RAM:
    - **Which menu:** the boot menu of this PC, or the own menu of another disk with Windows on it (a Windows To Go drive, an attached VHD). On another disk the UEFI (`\EFI\Microsoft\Boot\BCD`) and BIOS (`\Boot\BCD`) menus on its EFI / system partition are written; that partition has no letter and gets one only while the job runs. The files are copied to a partition of the same disk, so the WinPE is in the menu on whatever PC the disk is started. That disk's menu is set to the text (Legacy) look: the blue graphical menu is drawn by the Windows being started and may not show on the first start of a Windows To Go, while the black text menu is shown by the boot manager itself before Windows starts. UEFI / BIOS booting does not change. If the disk is attached to this PC as a VHD, the entries point to the partition on the disk itself, not to the VHD file on this PC, so the WinPE is found when the disk is started in a virtual machine or on another PC too.
    - **DOS tools (BIOS):** if the ISO has the DOS tools of Sergei Strelec (`\SSTR\DOS\*.mbr` with their images: MemTest86+, MHDD, Victoria and others), they are put on the Tools list of the BIOS menu, with the names from its `menu.lst`. They start only on BIOS, so the UEFI menu does not get them.
    - **WIM:** copied to `\WinBoot` on the chosen partition.
    - **ISO / folder:** the WIM entries of the ISO's boot menu are read; those that fit the chosen menu (UEFI / BIOS, architecture) are listed and you choose which to add. The ISO's files are copied to the root of the partition at the same paths as in the ISO (for example `\SSTR`), except its own boot files (`bootmgr`, `\boot`, `\efi`) and the WIMs of the entries left out. So when the WinPE starts, it finds its tool folders by searching the drives (like Sergei Strelec).
    - If the ISO has nothing but the chosen WIMs (a plain WinPE ISO with only `\sources\boot.wim`, for example), nothing is put at the root; the WIMs go to `\WinBoot` like a single WIM. Files are copied to the root only when the ISO has other folders the WinPE looks for.
    - Files already at the root that were not put there by WinBoot Studio are never overwritten; if there is one, nothing is started. Files added earlier from the same ISO are not copied again but shared.
    - Only partitions the boot manager can read are listed: NTFS / FAT32 on an internal disk for this PC's menu, on the disk itself for another disk's menu. Partitions encrypted with BitLocker are not listed.
    - The boot image and architecture of the WIM are checked: WIMs that can not be started (like `install.wim`) and architectures that do not fit the menu (for example 32-bit on UEFI) are not accepted. Windows Setup ISOs are not supported (started from the hard disk, Setup does not find `install.wim`).
    - The name in the menu and the menu wait can be set. The boot menu (BCD) is backed up to `ProgramData\WinBoot Studio` before each change.
    - The entries of each addition and the files it copied are written to a record in the hidden `\WinBoot` folder. Additions are listed in the same window and can be removed: their entries and the files copied only for them are deleted; files another addition also uses stay. Do not delete or move these files by hand.

    > ⚠️ ISO / folder support is for WinPEs that search the drives for their own folders when they start (like Sergei Strelec). ISOs that expect their files only on their own boot media (CD / USB), or whose boot menu does not start a WIM through the Windows Boot Manager (Grub4Dos / Syslinux only), do not work this way.

    ![Add WinPE to the boot menu](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_peboot.png)
- **Antivirus blocks:** some tools on WinPE ISOs (password reset, remote desktop, ...) may be blocked by the antivirus. These files are skipped and written to the log, and the job goes on; the number of skipped files is shown at the end. The drive is still made; only those tools are missing.
- **Safety:** system and boot disks are never listed. Before writing, the disk to be erased is shown with all of its partitions. If the selected ISO file is stored on the target USB drive itself, the job does not start (erasing the drive would delete the ISO too). In addition, `WinBoot-Studio.bat` runs a **SHA-256 self-integrity check** on its script body at every launch and refuses to run with a clear warning if the file has been accidentally edited or corrupted.
- **Convenience:** the device list refreshes itself when a USB drive is plugged in or removed. Progress, remaining time, cancel, and a log window that can be saved.
- **Light and dark theme:** switch with the sun / moon icon at the top right; the choice is kept for the next start.

  ![Light theme](https://github.com/abdullah-erturk/WinBoot-Studio/raw/main/images/en_main_light.png)
- **Multilingual:** English, Turkish, German, French, Spanish, Italian, Dutch, Russian, Ukrainian, Hungarian, Korean and Traditional Chinese included; new languages are easy to add (see below).

## Comparison

| Feature | WinBoot Studio v5 | Rufus | balenaEtcher |
| :--- | :---: | :---: | :---: |
| **Platform** | Windows 10 / 11 | Windows 8+ | Windows, macOS, Linux |
| **Distribution / size** | ~1.5 MB single `.bat` (no install) | ~1.5 MB single `.exe` (native C) | ~150 MB+ (Electron) |
| **Windows Setup USB (4 GB+ WIM & Secure Boot)** | ✅ | ✅ | ❌ |
| **Windows 11 requirement bypass (TPM / RAM / MSA)** | ✅ | ✅ | ❌ |
| **Windows To Go** | ✅ | ✅ | ❌ |
| **Multiboot USB (multiple Windows / WinPE images)** | ✅ | ❌ | ❌ |
| **Add / remove ISO/WIM on a prepared USB without formatting** | ✅ | ❌ | ❌ |
| **Standalone WinPE `.wim` & extracted ISO folders** | ✅ | ❌ | ❌ |
| **Built-in `AutoUnattend.xml` builder** *(apps, Wi-Fi, `winget`, theme)* | ✅ | ❌ *(basic options)* | ❌ |
| **Driver integration** *(`\$WinPEDriver$` / drivers of this PC)* | ✅ | ❌ | ❌ |
| **USB → bootable ISO creation** | ✅ | ❌ *(disk image only)* | ❌ |
| **Add WinPE to PC / VHD boot menu (BCD)** | ✅ | ❌ | ❌ |
| **FAT32 formatting over 32 GB** | ✅ *(up to 2 TB)* | ✅ | ❌ |
| **USB capacity / write test & checksums** | ✅ *(Quick / Full + MD5/SHA)* | ✅ *(Bad blocks + MD5/SHA)* | ⚠️ *(post-flash verify only)* |
| **Linux ISOs, FreeDOS & raw DD / `.img` flashing** | ❌ | ✅ | ✅ |
| **Multi-drive simultaneous flashing** | ❌ | ❌ | ✅ |
| **No ads / telemetry** | ✅ | ✅ | ❌ |

> **Summary:** **WinBoot Studio** focuses entirely on Windows Setup, WinPE and Windows To Go workflows (multiboot, standalone `.wim`, drivers & `AutoUnattend.xml`, USB → ISO, BCD WinPE). **Rufus** is the fastest native C tool for single-image Windows and Linux/DD flashing. **balenaEtcher** is a cross-platform raw image flasher best suited for Linux and Raspberry Pi / SD card `.img` files.

## Usage

1. Plug in the USB drive and run `WinBoot-Studio.bat`.
2. Click **Browse...** and choose the ISO, a standalone WinPE `.wim` (or `install.wim` / `install.esd`), choose an extracted ISO folder with the folder button, or drop the file on the window. To prepare the drive without an image, turn on **Empty UEFI:NTFS drive (no image)**.
3. Select the USB drive under **Target device**. USB hard drives and VHD/VHDX disks are listed when the matching switch is on.
4. Choose **Mode**, **Partition layout**, **Partition scheme** and the other options. If unsure, Automatic and MBR are fine.
5. Optionally, add more ISOs or WinPE `.wim` files to the same USB drive with **Extra ISOs (WinPE / Windows)**.
6. Click **START**, tick the Windows setup options you want and confirm the erase warning.
7. To make an ISO copy of the prepared USB drive, use the **USB → ISO** button (optional).
8. Use the **Tools** menu to change the ISO/WIMs on a prepared drive, restore a drive to a normal one, or create an `AutoUnattend.xml`.

> ⚠️ **All partitions and data on the selected disk are erased.** (Adding / removing ISO/WIMs does not erase the drive.)

See [CHANGELOG.md](CHANGELOG.md) for the version history.

## Requirements

- Windows 10 or Windows 11
- Administrator rights
- Windows PowerShell 5.1 and .NET Framework 4.x (included with Windows)

## The `src` folder (for developers and translators)

`WinBoot-Studio.bat` is a **generated file**; do not edit it directly. It is built from the parts in the `src` folder by `src\build.ps1`. Users only need `WinBoot-Studio.bat`; the `src` folder is not needed to run the program.

| File / folder | Contents |
|---|---|
| `launcher.bat` | The batch lines at the top of the file (start the script with PowerShell) |
| `app.ps1` | The program itself: window logic, disk operations, unattend files |
| `ui.cs` | Dark theme and window controls (C#, compiled in memory when the program starts) |
| `lang\*.ini` | Language files, one per language (`en.ini` is the base language) |
| `data\auto.cmd` | Windows 11 in-place upgrade helper |
| `data\uefi-ntfs.img` | UEFI:NTFS boot partition image (unmodified copy) |
| `build.ps1` | Puts the parts together and writes `..\WinBoot-Studio.bat` |
| `drag-drop_build.ps1.bat` | Double-click to run the build |

### Building

Double-click `src\drag-drop_build.ps1.bat`, or run:

```powershell
powershell -ExecutionPolicy Bypass -File src\build.ps1
```

The build checks for missing translations (English is used and they are listed), `{0}` placeholders missing from a translation, unknown or duplicate keys, the SHA-256 of `uefi-ntfs.img`, the PowerShell syntax of the result, and embeds the SHA-256 hash of the script body for launch-time integrity verification. Nothing is written if there is an error.

### Adding a language

1. Copy `src\lang\en.ini` to a file named after the language code, such as `pl.ini` or `pt-br.ini`.
2. Translate only the values after `=`; put the name of the language in `langName`.
3. Run the build. The new language appears in the language menu by itself, and it is selected at start-up when it matches the Windows display language.

The rules are written at the top of every `.ini` file: `\n` starts a new line, a value that must keep leading or trailing spaces goes in `"double quotes"`, and multi-line texts go between `<<<` and `>>>`.

## Credits and licenses

- **UEFI:NTFS** © Pete Batard, GPLv2 or later: <https://github.com/pbatard/uefi-ntfs>. The image is taken unmodified from the [Rufus](https://github.com/pbatard/rufus/tree/master/res/uefi) repository.
- **auto.cmd:** AveYo / lzw29107 ([MediaCreationTool.bat](https://github.com/lzw29107/MediaCreationTool.bat))
- **Based on the work of:** @rpo, @freddie-o, @BAU & @abbodi1406, @mustafa-gotr (bensuslu11)
- **Translations:** Korean by [VenusGirl](https://github.com/VenusGirl), Italian by [garf02](https://github.com/garf02)

</details>

---

<div align="center">

Made with ❤️ by [Abdullah ERTÜRK](https://github.com/abdullah-erturk)

[🌐 erturk-dev.netlify.app](https://erturk-dev.netlify.app)  
  
</div>
