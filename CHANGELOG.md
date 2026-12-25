# Changelog

<details>
<summary><b>🇹🇷 Türkçe</b></summary>

## Sürüm geçmişi

### v5.1

#### İyileştirmeler

- **Orijinal ISO/WIM tarih ve saatlerini koruma:** USB belleğe kopyalanan tüm dosya ve klasörlerin (Windows 11 gereksinim atlatma uygulanan `boot.wim` dahil) `CreationTime` ve `LastWriteTime` tarih/saat bilgileri artık kaynak ISO/WIM ile otomatik olarak eşitlenir.
- **Macarca çeviri güncellemesi:** Macarca dil dosyası (`hu.ini`) kapsamlı biçimde güncellendi ve iyileştirildi ([Zityi](https://github.com/Zityi)).

#### Düzeltmeler

- **Hazır USB'ye ISO/WIM ekle / çıkar uyarıları:** Bölümleri sonradan değiştirilmiş bir USB sürücü seçildiğinde bu pencerede yanlışlıkla *"ISO oluşturulamaz"* uyarısının çıkması düzeltildi (`errMgChanged`); ayrıca `FAT32 + NTFS` yapısındaki USB'nin küçük FAT32 önyükleme bölümü dolduğunda kullanıcıyı sonradan büyük ISO/WIM eklemek için **UEFI:NTFS** bölüm yapısına yönlendiren daha açıklayıcı uyarı eklendi (`errMgBootSpace`).

### v5.0

#### Yeni özellikler

- **Tek başına WinPE `.wim` desteği (ISO olmadan):** Tek dosyalı WinPE `.wim` imajları artık ISO dosyasına gerek kalmadan doğrudan ana imaj olarak, **Ek ISO'lar (WinPE / Windows)** penceresinde ve **Hazır USB'ye ISO/WIM ekle / çıkar** aracında seçilebilir ya da sürükle-bırak ile eklenebilir.
  - Gerekli Microsoft imzalı `\boot` ve `\efi` önyükleme dosyaları ile BIOS / UEFI BCD depoları çalıştırılan Windows'tan otomatik üretilir (Güvenli Önyükleme ve **USB → ISO** ile tam uyumlu).
  - WIM dosyasının özgün adı `sources\` altında korunur ve önyükleme menüsünde kullanıcının belirlediği ad gösterilir.
  - Yanlış seçimleri engellemek için sıkı doğrulama eklendi: önyüklenebilir olmayan WIM'ler, Windows Kurulum `boot.wim` dosyaları ve harici klasörlere ihtiyaç duyan paketlerin içindeki WIM'ler (ör. Sergei Strelec, Hiren's, DLC, MediCat vb.) tek başına seçildiğinde reddedilir; kullanıcı ISO dosyasını veya klasörü seçmeye yönlendirilir.

#### İyileştirmeler

- **Otomatik SHA-256 bütünlük denetimi:** `build.ps1` derleme sırasında betik gövdesinin SHA-256 özetini `WinBoot-Studio.bat` içine gömer. Dosya her açılışta çalıştırılmadan önce doğrulanır; yanlışlıkla düzenlenmiş veya bozulmuşsa yönetici izni bile istenmeden 12 dilde destekli, orijinal sürümü indirmek için tıklanabilir GitHub bağlantısı içeren bir uyarı penceresiyle durdurulur.
- **Windows To Go:** Windows 8 / 8.1 / 10 / 11 dışındaki desteklenmeyen eski sürümler (Windows 7 / Vista) için işlem başlamadan önce açık bir uyarı gösterilir (Windows 7 önyüklenebilir kurulum USB'si desteklenmeye devam eder).
- **Kapasite ve yazma testi:** Arızalı USB sürücülerde arka arkaya 16 gerçek G/Ç (I/O) hatası alındığında test gereksiz beklemeden erken sonlandırılır ve yazılmamış alanlar okuma aşamasında atlanır.
- **Arayüz metinleri:** 12 dilin tamamında ilgili düğme ve menü metinleri `ISO/WIM ekle...` ve `Hazır USB'ye ISO/WIM ekle / çıkar` olarak güncellendi.
- Tüm uygulama ekran görüntüleri v5.0 arayüzüyle yüksek çözünürlükte yenilendi.
- `README.md` dosyasına WinBoot Studio, Rufus ve balenaEtcher karşılaştırma tablosu eklendi.

#### Düzeltmeler

- **Windows To Go `bcdboot` hataları:** Yeni Windows 11 sürümlerinde eski Windows 8 / 10 LTSC imajlarıyla Windows To Go oluşturulurken ana sistemin `bcdboot.exe` aracının başarısız olması (ör. çıkış kodu 193) düzeltildi; bu durumda uygulanan Windows imajının kendi `Windows\System32\bcdboot.exe` aracıyla önyükleme dosyaları otomatik olarak yeniden oluşturulur.
- **Önyükleme menüsü girdileri:** Tek başına WIM ile oluşturulan BCD depolarında `{ramdiskoptions}` açıklaması nedeniyle tüm menü girdilerinin `"Ramdisk Options"` adıyla görünmesi düzeltildi; her girdi artık kullanıcının verdiği menü adıyla görünür.
- **Hata iletileri:** Bazı doğrulama uyarılarında parametrelerin `(System.Object[])` olarak görünmesine neden olan biçimlendirme hatası düzeltildi.
- **Yüksek DPI düzeni:** **Ek ISO'lar (WinPE / Windows)** penceresindeki 3 satırlık ipucu metninin yüksek ölçeklendirmede alt satırının kırpılması düzeltildi.

### v4.0

#### Yeni özellikler

- **Araçlar menüsü:**
  - **ISO sağlama toplamı:** Bir dosyanın MD5, SHA-1 ve SHA-256 değerleri tek okumada hesaplanır; yayınlanan değer yapıştırılırsa hangisiyle eşleştiği gösterilir.
  - **Kapasite ve yazma testi:** USB sürücü silinip yazılır ve geri okunur; olduğundan büyük görünen sahte bellekler ve yazılamayan alanlar bulunur. Hızlı (örnekleme) ve tam (her sektör) test seçilebilir. Sahte bellekte gerçek kapasite hesaplanır ve sürücü yalnızca çalışan alan kadar biçimlendirilir.
  - **Önyükleme menüsüne WinPE ekleme:** Bir WinPE WIM dosyası, WinPE ISO'su ya da açılmış ISO klasörü disk biçimlendirmeden bu bilgisayarın ya da Windows olan başka bir diskin (Windows To Go sürücüsü, VHD) Windows Önyükleme Yöneticisi'ne eklenir ve RAM'den başlatılır. Başka bir diskte o diskin kendi UEFI ve BIOS menülerine yazılır ve menü, Windows açılmadan önce gösterilmesi için metin (Legacy) görünümüne alınır. VHD olarak bağlı bir diskte girdiler bu bilgisayardaki VHD dosyasını değil diskin kendi bölümünü gösterir, böylece disk sanal makinede de açılır. ISO'dan eklenecek girdiler seçilir. Sergei Strelec'in DOS araçları (MemTest86+, MHDD, Victoria…) BIOS menüsünün Araçlar bölümüne eklenir. ISO'da seçilen WIM'lerden başka dosya yoksa WIM'ler `\WinBoot` klasörüne konur; başka klasörleri de varsa ISO'nun dosyaları bölümün köküne aynı yerlerine kopyalanır (kendi klasörlerini sürücülerde arayan WinPE'ler için, Sergei Strelec gibi), var olan yabancı dosyaların üzerine yazılmaz. Kopyalanan dosyalar gizli `\WinBoot` klasöründeki kayıt dosyasında tutulur ve kaldırırken yalnızca onlar silinir. WIM'in önyükleme imajı, mimarisi ve hedef bölümün BitLocker durumu denetlenir; BCD her değişiklikten önce yedeklenir. Eklenen girdiler aynı pencereden kaldırılabilir.

#### İyileştirmeler

- **32 GB üstünde FAT32:** "Sürücüyü normale döndür" penceresinde FAT32 artık 2 TB'a kadar seçilebilir. Windows 32 GB üstünde FAT32 biçimlendirmediği için dosya sistemini WinBoot Studio kendisi yazar; başlamadan önce FAT32'de tek dosyanın 4 GB'tan büyük olamayacağı hatırlatılır.
- Hakkında penceresindeki "Nasıl kullanılır" metni yeni araçlara göre güncellendi.

### v3.0

#### Yeni özellikler

- **Klasörden kaynak:** ISO yerine açılmış bir ISO klasörü (ör. Sergei Strelec) hem ana imaj hem de ek ISO olarak kullanılabilir. Klasör seçimi Gezgin tarzı modern pencereyle yapılır ve son kullanılan klasör hatırlanır.
- **Sürükle-bırak:** ISO, `install.wim` / `install.esd` ya da klasör ana pencereye, ek ISO'lar ise ilgili pencereye sürüklenerek eklenir.
- **Donanım sürücüsü ekleme:** Bir sürücü klasörü ya da bu bilgisayarın sürücüleri (disk denetleyicileri, ağ, USB, giriş aygıtları, yonga seti) `\$WinPEDriver$` klasörüne kopyalanır; Windows Kurulumu bunları kendisi yükler. Windows To Go'da sürücüler kurulan Windows'a DISM ile eklenir.
- **Araçlar menüsü:**
  - **Hazır USB'ye ISO ekleme / çıkarma:** Sürücü biçimlendirilmeden ISO eklenir, çıkarılır, menüdeki sırası değiştirilir. USB'deki ISO'ların menü adları, varsayılan girdi ve menü bekleme süresi de sonradan değiştirilebilir. Ana imaj pencerede ayrı bir satırda gösterilir. Başka bir ISO'nun da kullandığı dosyalar silinmez.
  - **Sürücüyü normale döndürme:** USB silinir ve tek bölümlü normal bir belleğe çevrilir (FAT32, exFAT ya da NTFS).
  - **AutoUnattend.xml oluşturucu:** Bilgisayar adı (`*`, `ARD-*`, `ARD-***` gibi joker karakterlerle rastgele ad), ürün anahtarı, dil, klavye, bölge biçimi, saat dilimi, en fazla 3 yerel hesap, disk 0 bölümlendirme, gereksinim atlatma, Microsoft hesabı (sonradan çıkan oturum açma hatırlatmaları dahil), gizlilik, BitLocker, koyu tema, dosya uzantıları, masaüstü simgeleri, hazır gelen uygulamaları kaldırma ve Başlat sabitleri (ikisi de listeden seçilir), Başlat menüsü, arama, kilit ekranı ve uygulamalardaki reklamları ve önerileri kapatma, Wi-Fi ağı ve ilk oturum komutları (`winget install` dahil; winget hazır olana kadar beklenir, çıktı günlüğe yazılır). Ayarlar dosyaya kaydedilip yeniden yüklenebilir (parolalar kaydedilmez). **Windows kurulum seçenekleri** penceresindeki **Oluştur...** düğmesiyle de açılır.
- **Yeni diller:** Macarca ve Geleneksel Çince.

#### İyileştirmeler

- Ana penceredeki ek ISO'lar menüdeki sıralarıyla kaydedilir; ISO ekle / çıkar penceresi bu sırayı gösterir.
- Hakkında penceresindeki "Nasıl kullanılır" metni yeni özelliklere göre güncellendi.
- Ekran görüntüleri v3.0'a göre yenilendi.

### v2.1

#### Yeni özellikler

- **Boş UEFI:NTFS sürücü:** İmaj seçmeden yalnızca önyükleme altyapısı hazırlanır: gizli UEFI:NTFS bölümü ve boş bir NTFS (ya da exFAT) bölümü. Kendi dosyalarınızı ve araçlarınızı sonradan kopyalarsınız. MBR seçildiğinde `\bootmgr` dosyasını yükleyen BIOS önyükleme kodu da yazılır ve günlükte denetlenir; böylece `bootmgr` kopyalandığında sürücü BIOS'ta da açılır.
- **Yeni diller:** Almanca, Fransızca, İspanyolca, Felemenkçe, Rusça ve Ukraynaca.

#### Düzeltmeler

- Bazı dillerde başlık, alt başlık ve açıklama metinlerinin alanına sığmayıp kesilmesi düzeltildi.
- İtalyancada iptal sorusundaki satır sonu düzeltildi ([garf02](https://github.com/garf02) ile birlikte).
- Korece çevirilerde terim birliği sağlandı ve metinler netleştirildi ([VenusGirl](https://github.com/VenusGirl)).

### v2.0

#### Yeni özellikler

- **Ek ISO'lar (WinPE / Windows):** Önyüklenebilir disk modunda aynı USB'ye birden fazla WinPE ve Windows kurulum ISO'su eklenebilir (çoklu önyüklemeli USB). Her ISO, BIOS ve UEFI önyükleme menüsünde ayrı bir girdi olarak görünür.
  - Birden fazla WinPE içeren ISO'larda (ör. Sergei Strelec) menüye hangi WinPE'lerin ekleneceği **Girdiler** penceresinden seçilir. Seçilmeyenlerin WIM dosyaları kopyalanmaz.
  - ISO'daki BIOS araçları (MemTest86+, Grub4Dos, MHDD, Victoria vb.) BIOS önyükleme menüsüne eklenebilir.
  - WIM dosyaları ISO'daki yollarıyla kopyalanır, böylece ISO'nun kendi menüleri (ör. Strelec'in Grub4Dos menüsü) çalışmaya devam eder. Aynı yolda başka bir dosya varsa WIM yeniden adlandırılır.
  - Ana imajın menü adı, varsayılan girdi ve menü bekleme süresi (0–999 saniye; 0 = menü gösterilmez) ayarlanabilir.
  - Girdilerin menüdeki sırası değiştirilebilir.
- **Birden fazla Windows kurulumu:** Ek olarak eklenen her Windows kurulum ISO'su kendi `install.wim` / `install.esd` dosyasını kurar. Windows 11 gereksinim atlatma ve katılımsız kurulum seçenekleri bu ISO'lara da uygulanır.
- **USB → ISO:** WinBoot Studio ile hazırlanmış bir USB'den (ek ISO'lar dahil) BIOS ve UEFI'de açılan bir ISO dosyası oluşturulur.
  - Sürücünün WinBoot Studio ile hazırlanıp hazırlanmadığı denetlenir. Windows To Go sürücülerinden ve bölümleri sonradan değiştirilmiş sürücülerden ISO oluşturulmaz.
  - Gerekli dosyalar varsa ISO, "Press any key to boot from CD or DVD" uyarısı olmadan açılır.
- **Virüsten koruma engeli:** Virüsten korumanın engellediği dosyalar (bazı WinPE araçları) işlemi durdurmaz; atlanır, günlüğe yazılır ve işlem sonunda kaç dosyanın atlandığı bildirilir.
- **Açık tema:** Sağ üstteki güneş / ay simgesiyle açık ve koyu tema arasında geçiş yapılır. Seçim bir sonraki açılışta da kullanılır.
- **Diller:** İtalyanca ve Korece dil dosyalarına v2'nin yeni özelliklerinin metinleri eklendi.

#### İyileştirmeler

- Günlük penceresi yeni satırları canlı olarak takip eder; yukarı kaydırılmışsa okunan yerde kalır.
- Hakkında penceresindeki "Nasıl kullanılır" metni yeni özelliklere göre güncellendi.
- Arayüz metinleri sadeleştirildi.

#### Düzeltmeler

- Ek Windows 10 kurulum ISO'larında (ör. LTSC) kurulumun `<ProductKey>` ayarını okuyamadığını bildirip durması düzeltildi.
- Ek Windows kurulum ISO'larında kurulumun `install.wim` dosyasını bulamaması ("medya sürücüsü eksik" uyarısı) düzeltildi. Her kurulum artık kendi klasöründen başlatılır.

### v1.0

- İlk sürüm: Windows kurulum, WinPE ve Windows To Go için önyüklenebilir USB oluşturma; Otomatik, FAT32 + NTFS ve UEFI:NTFS bölüm yapıları; MBR / GPT; Windows 11 gereksinim atlatma ve katılımsız kurulum seçenekleri; Türkçe ve İngilizce arayüz.
- Katkılar: Korece ([VenusGirl](https://github.com/VenusGirl)) ve İtalyanca ([garf02](https://github.com/garf02)) çeviriler.

</details>

<details>
<summary><b>🇬🇧 English</b></summary>

## Version history

### v5.1

#### Improvements

- **Preserve original ISO/WIM timestamps:** All files and folders copied to the USB drive (including a Windows 11 bypass-patched `boot.wim`) now automatically preserve their original `CreationTime` and `LastWriteTime` attributes from the source ISO/WIM.
- **Hungarian translation update:** Updated and refined the Hungarian translation (`hu.ini`) ([Zityi](https://github.com/Zityi)).

#### Fixes

- **Add / remove ISO/WIM error messages:** Fixed selecting a drive whose partitions were modified after preparation erroneously saying *"so an ISO cannot be made"* inside this window (`errMgChanged`), and added a clearer space error when the small FAT32 boot partition of a `FAT32 + NTFS` drive fills up, recommending the **UEFI:NTFS** layout for adding large ISO/WIM files later (`errMgBootSpace`).

### v5.0

#### New features

- **Standalone WinPE `.wim` support (no ISO needed):** Single-file WinPE `.wim` images can now be selected directly or dropped as the main image, in **Extra ISOs (WinPE / Windows)**, and in **Add or remove ISO/WIM** on a prepared USB drive without needing an ISO file.
  - The required Microsoft-signed `\boot` and `\efi` boot files and BIOS / UEFI BCD stores are synthesized automatically from the host Windows (fully compatible with Secure Boot and **USB → ISO**).
  - The original WIM filename is preserved under `sources\`, and the boot menu displays the name chosen by the user.
  - Strict validation prevents user mistakes: non-bootable WIMs, Windows Setup `boot.wim` files, and WIMs from multi-folder suites that rely on external directories (such as Sergei Strelec, Hiren's, DLC, MediCat, etc.) are refused as standalone WIMs, guiding the user to pick the ISO or folder instead.

#### Improvements

- **Automatic SHA-256 self-integrity check:** `build.ps1` embeds the SHA-256 hash of the script body into `WinBoot-Studio.bat`. Every launch verifies the file before execution; if accidentally edited or corrupted, it stops before even requesting elevation and shows a localized warning (all 12 languages) with a clickable GitHub link to download the original release.
- **Windows To Go:** Unsupported older versions (Windows 7 / Vista) are caught upfront with a clear message before partitioning starts (Windows 8 / 8.1 / 10 / 11 Windows To Go and Windows 7 bootable Setup USBs remain fully supported).
- **Capacity and write test:** Stops early after 16 consecutive real I/O errors on failing USB drives and skips reading unwritten areas.
- **UI wording:** Updated relevant buttons and menu entries across all 12 languages to **Add ISO/WIM...** and **Add or remove ISO/WIM**.
- Refreshed all application screenshots in high resolution for v5.0.
- Added a WinBoot Studio vs Rufus vs balenaEtcher comparison table to `README.md`.

#### Fixes

- **Windows To Go `bcdboot` failures:** Fixed `bcdboot.exe` failing (e.g. exit code 193) when creating Windows To Go drives from older Windows 8 / 10 LTSC images on newer Windows 11 builds by automatically retrying with the applied image's own `Windows\System32\bcdboot.exe`.
- **Boot menu entry names:** Fixed all boot menu entries showing as `"Ramdisk Options"` when synthesizing BCD stores for standalone WIMs due to `{ramdiskoptions}` inheriting a description; each entry now displays the user-specified menu name.
- **Error message formatting:** Fixed argument passing that caused `(System.Object[])` to appear in some validation warnings.
- **High-DPI layout:** Fixed the bottom line of the 3-line hint text in **Extra ISOs (WinPE / Windows)** clipping at higher display scales.

### v4.0

#### New features

- **Tools menu:**
  - **ISO checksum:** MD5, SHA-1 and SHA-256 of a file are calculated in one read; paste a published value and the window shows which one it matches.
  - **Capacity and write test:** the USB drive is erased, written and read back, to find drives that show more space than they have and areas that can not be written. Quick (samples) or full (every sector). For a fake drive the real capacity is worked out and only the part that works is formatted.
  - **WinPE in the boot menu:** a WinPE WIM, a WinPE ISO or an extracted ISO folder is added to the Windows Boot Manager of this PC or of another disk with Windows (a Windows To Go drive, a VHD) without formatting any disk, and started in RAM. On another disk, its own UEFI and BIOS menus are written, and the menu is set to the text (Legacy) look so it is shown before Windows starts. On a disk attached as a VHD, the entries point to the partition on the disk itself, not to the VHD file on this PC, so the disk starts in a virtual machine too. The entries of an ISO are chosen. The DOS tools of Sergei Strelec (MemTest86+, MHDD, Victoria…) go on the Tools list of the BIOS menu. If the ISO has nothing but the chosen WIMs, the WIMs go to `\WinBoot`; if it has other folders too, its files are copied to the root of the partition at the same paths (for WinPEs that search the drives for their folders, like Sergei Strelec), and existing files of others are never overwritten. The copied files are kept in a record in the hidden `\WinBoot` folder, and only those are deleted on removal. The boot image and architecture of the WIM and the BitLocker state of the target partition are checked; the BCD is backed up before each change. Added entries can be removed in the same window.

#### Improvements

- **FAT32 over 32 GB:** in the "Restore a USB drive" window FAT32 can now be chosen for drives up to 2 TB. Windows does not format FAT32 over 32 GB, so WinBoot Studio writes the file system itself; before it starts you are reminded that a single file on FAT32 cannot be larger than 4 GB.
- The "How to use" text in the About window covers the new tools.

### v3.0

#### New features

- **Folder sources:** an extracted ISO folder (e.g. Sergei Strelec) can be used instead of an ISO, both as the main image and as an extra ISO. Folders are chosen with a modern Explorer-style window that remembers the last folder.
- **Drag and drop:** drop an ISO, `install.wim` / `install.esd` or a folder on the main window, and extra ISOs on their window.
- **Add drivers:** a driver folder, or the drivers of this PC (disk controllers, network, USB, input, chipset), is copied to `\$WinPEDriver$`; Windows Setup loads them by itself. For Windows To Go the drivers are added to the installed Windows with DISM.
- **Tools menu:**
  - **Add / remove ISOs on a prepared USB drive:** ISOs are added, removed and put in a new menu order without formatting the drive. The menu names of the ISOs on the drive, the default entry and the menu timeout can be changed afterwards too. The main image has its own row in the window. Files another ISO also uses are kept.
  - **Restore a USB drive:** erases the drive and makes it a normal drive with one partition (FAT32, exFAT or NTFS).
  - **AutoUnattend.xml builder:** computer name (random names with wildcards such as `*`, `ARD-*`, `ARD-***`), product key, language, keyboard, region format, time zone, up to 3 local accounts, disk 0 partitioning, requirement bypass, Microsoft account (including the later sign-in reminders), privacy, BitLocker, dark theme, file name extensions, desktop icons, removal of built-in apps and the Start pins (both chosen from a list), turning off ads and suggestions in Start, search, the lock screen and apps, a Wi-Fi network and first sign-in commands (`winget install` included; it waits until winget is ready and writes the output to a log). The settings can be saved to a file and loaded again (passwords are not saved). It also opens with the **Create...** button in the **Windows setup options** window.
- **New languages:** Hungarian and Traditional Chinese.

#### Improvements

- The extra ISOs keep their menu order on the drive; the Add / remove ISOs window shows them in that order.
- The "How to use" text in the About window covers the new features.
- The screenshots were updated for v3.0.

### v2.1

#### New features

- **Empty UEFI:NTFS drive:** prepares only the boot structure, without an image: the hidden UEFI:NTFS partition and an empty NTFS (or exFAT) partition. You copy your own files and tools afterwards. With MBR, BIOS boot code that loads `\bootmgr` is written too and checked in the log, so the drive also boots on BIOS once `bootmgr` is copied there.
- **New languages:** German, French, Spanish, Dutch, Russian and Ukrainian.

#### Fixes

- Titles, subtitles and hints that were cut off in some languages now fit.
- The line break in the Italian cancel question was fixed (together with [garf02](https://github.com/garf02)).
- Korean translations: consistent terms and clearer messages ([VenusGirl](https://github.com/VenusGirl)).

### v2.0

#### New features

- **Extra ISOs (WinPE / Windows):** in Bootable disk mode, several WinPE and Windows Setup ISOs can be put on the same USB drive (multiboot USB). Each ISO gets its own entry in the BIOS and UEFI boot menu.
  - For ISOs with several WinPEs (e.g. Sergei Strelec), the **Entries** window chooses which of them go to the menu. The WIM files of the others are not copied.
  - The ISO's BIOS tools (MemTest86+, Grub4Dos, MHDD, Victoria, ...) can be added to the BIOS boot menu.
  - WIM files are copied with their path in the ISO, so the ISO's own menus (e.g. Strelec's Grub4Dos menu) keep working. If another file already uses that path, the WIM is renamed.
  - The main image's menu name, the default entry and the menu timeout (0–999 seconds; 0 = no menu) can be set.
  - The order of the entries in the menu can be changed.
- **Several Windows installations:** every extra Windows Setup ISO installs its own `install.wim` / `install.esd`. The Windows 11 requirement bypass and the unattended setup options apply to these ISOs as well.
- **USB → ISO:** makes an ISO file that boots on BIOS and UEFI from a USB drive prepared with WinBoot Studio (extra ISOs included).
  - The drive is checked to have been made by WinBoot Studio. Windows To Go drives and drives whose partitions were changed afterwards are refused.
  - When the needed files are there, the ISO boots without the "Press any key to boot from CD or DVD" prompt.
- **Antivirus blocks:** files blocked by the antivirus (some WinPE tools) no longer stop the job; they are skipped, written to the log, and the number of skipped files is shown at the end.
- **Light theme:** switch between the light and dark theme with the sun / moon icon at the top right. The choice is kept for the next start.
- **Languages:** the Italian and Korean language files got the texts of the new v2 features.

#### Improvements

- The log window follows new lines live; when scrolled up, it stays where you are reading.
- The "How to use" text in the About window covers the new features.
- The user interface texts were simplified.

#### Fixes

- Extra Windows 10 Setup ISOs (e.g. LTSC) no longer stop with an error that the `<ProductKey>` setting can not be read.
- Extra Windows Setup ISOs no longer fail to find their `install.wim` (the "media driver missing" prompt). Every Setup now starts from its own folder.

### v1.0

- First release: bootable USB drives for Windows Setup, WinPE and Windows To Go; Automatic, FAT32 + NTFS and UEFI:NTFS partition layouts; MBR / GPT; Windows 11 requirement bypass and unattended setup options; Turkish and English user interface.
- Contributions: Korean ([VenusGirl](https://github.com/VenusGirl)) and Italian ([garf02](https://github.com/garf02)) translations.

</details>
