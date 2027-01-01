{ inputs, ... }:
inputs."nixpkgs".lib.extend (
  _final: prev: {
    licenses = prev.licenses // {
      # nixpkgs' unfree license, but with `free = true` so evaluating these
      # packages does not require `allowUnfree`. They are still labelled as
      # unfree in metadata and docs.
      unfree = prev.licenses.unfree // {
        free = true;
      };
      fsl11Mit = prev.licenses.fsl11Mit // {
        free = true;
      };
    };

    maintainers = prev.maintainers // {
      silicalet = {
        github = "silicalet";
        githubId = 188071249;
        name = "Mr. why";
      };
      dachxy = {
        github = "DACHXY";
        githubId = 47590416;
        name = "DACHXY";
      };
      sleroq = {
        github = "sleroq";
        githubId = 52239427;
        name = "Sleroq";
      };
      Ign1x = {
        github = "Ign1x";
        githubId = 115052661;
        name = "ign1x";
      };
      wanderer = {
        github = "wanderer";
        githubId = 158211;
        name = "Martin Becze";
      };
      RestartDK = {
        github = "RestartDK";
        githubId = 58006998;
        name = "Daniel Kumlin";
      };
      vshulcz = {
        github = "vshulcz";
        githubId = 99616188;
        name = "vshulcz";
      };
      akshatagarwl = {
        github = "akshatagarwl";
        githubId = 51334444;
        name = "Akshat Agarwal";
      };
      ak2k = {
        github = "ak2k";
        githubId = 19240940;
        name = "Adam";
      };
      andreszb = {
        github = "andreszb";
        githubId = 3385877;
        name = "Andrés Zambrano";
      };
      atimofeev = {
        github = "atimofeev";
        githubId = 39891735;
        name = "Artem Timofeev";
      };
      Bad3r = {
        github = "Bad3r";
        githubId = 25513724;
        name = "Bad3r";
      };
      chernistry = {
        github = "chernistry";
        githubId = 73943355;
        name = "chernistry";
      };
      dancodes = {
        github = "dan-online";
        githubId = 41877062;
        name = "DanCodes";
      };
      _27Aaron = {
        github = "27Aaron";
        githubId = 85681241;
        name = "Aaron";
      };
      ypares = {
        github = "YPares";
        githubId = 1377233;
        name = "Yves Parès";
      };
      Chickensoupwithrice = {
        github = "Chickensoupwithrice";
        githubId = 22575913;
        name = "Anish Lakhwara";
      };
      mulatta = {
        github = "mulatta";
        githubId = 67085791;
        name = "Seungwon Lee";
      };
      garbas = {
        github = "garbas";
        githubId = 20208;
        name = "Rok Garbas";
      };
      afterthought = {
        github = "afterthought";
        githubId = 198010;
        name = "Charles Swanberg";
      };
      xbpk3t = {
        github = "xbpk3t";
        githubId = 8591495;
        name = "xbpk3t";
      };
      xorilog = {
        github = "xorilog";
        githubId = 5818406;
        name = "Christophe Boucharlat";
      };
      commandodev = {
        github = "commandodev";
        githubId = 87764;
        name = "Ben Ford";
      };
      afjcjsbx = {
        github = "afjcjsbx";
        githubId = 10548612;
        name = "Mauro";
      };
      odysseus0 = {
        github = "odysseus0";
        githubId = 8635094;
        name = "George Zhang";
      };
      yutakobayashidev = {
        github = "yutakobayashidev";
        githubId = 91340399;
        name = "Yuta Kobayashi";
      };
      zrubing = {
        github = "zrubing";
        githubId = 21324081;
        name = "Rubing";
      };
      titaniumtown = {
        github = "titaniumtown";
        githubId = 11786225;
        name = "Simon Gardling";
      };
      aliez-ren = {
        github = "aliez-ren";
        githubId = 8287771;
        name = "Aliez Ren";
      };
      SecBear = {
        github = "SecBear";
        githubId = 253731654;
        name = "Bryce Thorpe";
      };
      PieterPel = {
        github = "PieterPel";
        githubId = 25645555;
        name = "Pieter Pel";
      };
      smdex = {
        github = "smdex";
        githubId = 105790745;
        name = "Sergii Maksymov";
      };
      kantorcodes = {
        github = "kantorcodes";
        githubId = 6068672;
        name = "Michael Kantor";
      };
      kusold = {
        github = "kusold";
        githubId = 509966;
        name = "Mike Kusold";
      };
      uesyn = {
        github = "uesyn";
        githubId = 17411645;
        name = "Shinya Uemura";
      };
      murlakatam = {
        github = "murlakatam";
        githubId = 38276;
        name = "Eugene Baranovsky";
      };
      pikdum = {
        github = "pikdum";
        githubId = 5122800;
        name = "pikdum";
      };
      benvinegar = {
        github = "benvinegar";
        githubId = 2153;
        name = "Ben Vinegar";
      };
      arch-fan = {
        github = "arch-fan";
        githubId = 55891793;
        name = "arch-fan";
      };
      fraggerfox = {
        github = "fraggerfox";
        githubId = 189939;
        name = "Santhosh Raju";
      };
      csanthiago = {
        github = "csanthiago";
        githubId = 8346803;
        name = "Cirios Santhiago";
      };
      scotttrinh = {
        github = "scotttrinh";
        githubId = 1682194;
        name = "Scott Trinh";
      };
      hobr = {
        github = "hobr";
        githubId = 13460388;
        name = "Hobr";
      };
      iainlane = {
        github = "iainlane";
        githubId = 321014;
        name = "Iain Lane";
      };
      kmjayadeep = {
        github = "kmjayadeep";
        githubId = 6793260;
        name = "Jayadeep KM";
      };
      ahacop = {
        github = "ahacop";
        githubId = 1678968;
        name = "Ara Hacopian";
      };
      poelzi = {
        github = "poelzi";
        githubId = 66107;
        name = "Daniel Poelzleithner";
      };
      r17x = {
        github = "r17x";
        githubId = 16365952;
        name = "RiN";
      };
      selmison = {
        github = "selmison";
        githubId = 24687232;
        name = "Selmison Miranda";
      };
      frankzvitale = {
        github = "frankzvitale";
        githubId = 171281102;
        name = "Frank Vitale";
      };
      RyougiShiki-214 = {
        github = "RyougiShiki-214";
        githubId = 53418317;
        name = "Shiki";
      };
      jvmncs = {
        github = "jvmncs";
        githubId = 7891333;
        name = "Jason Mancuso";
      };
      JachinShen = {
        github = "JachinShen";
        githubId = 20773762;
        name = "JachinShen";
      };
      whazor = {
        github = "whazor";
        githubId = 184182;
        name = "Nanne";
      };
      imxyy1soope1 = {
        github = "imxyy1soope1";
        githubId = 103114856;
        name = "imxyy_soope_";
      };
      jossephus = {
        github = "jossephus";
        githubId = 46337696;
        name = "Josseph";
      };
      luciusmagn = {
        github = "luciusmagn";
        githubId = 8401799;
        name = "Lukáš Hozda";
      };
      shzhng = {
        github = "shzhng";
        githubId = 8622519;
        name = "Shuo Zheng";
      };
      vidhanio = {
        github = "vidhanio";
        githubId = 41439633;
        name = "Vidhan Bhatt";
      };
      adithyagenie = {
        github = "adithyagenie";
        githubId = 42895613;
        name = "Adithya Balasubramani";
      };
      willenbug = {
        github = "willenbug";
        githubId = 76489193;
        name = "Brayden Willenborg";
      };
      jonjitsu = {
        github = "jonjitsu";
        githubId = 5445990;
        name = "jonjitsu";
      };
      jiezhuzzz = {
        github = "jiezhuzzz";
        githubId = 45086830;
        name = "Jie Zhu";
      };
      bet4it = {
        github = "bet4it";
        githubId = 16643669;
        name = "Bet4";
      };
      ankarhem = {
        github = "ankarhem";
        githubId = 14110063;
        name = "Jakob Ankarhem";
      };
      _74k1 = {
        github = "74k1";
        githubId = 49000471;
        name = "Tim";
      };
      xqliu = {
        github = "xqliu";
        githubId = 22554;
        name = "Lawrence Liu";
      };
      YuXiangggg = {
        github = "YuXiangggg";
        githubId = 101375747;
        name = "YuXiangggg";
      };
      wtf9880 = {
        github = "wtf9880";
        githubId = 231052470;
        name = "wtf9880";
      };
      cheerfulScumbag = {
        github = "cheerfulScumbag";
        githubId = 164391367;
        name = "cheerfulScumbag";
      };
      YoanWai = {
        github = "YoanWai";
        githubId = 106609173;
        name = "Yoan Wainmann";
      };
      imkarrer = {
        github = "imkarrer";
        githubId = 7797790;
        name = "Isaac Karrer";
      };
      arthurk = {
        github = "arthurk";
        githubId = 23406;
        name = "Arthur Koziel";
      };
      dxops = {
        github = "dxops";
        githubId = 1804871;
        name = "Serhii Zhuravel";
      };
      hackardoX = {
        github = "hackardoX";
        githubId = 10788630;
        name = "Andrea Accardo";
      };
      j4n-r = {
        github = "j4n-r";
        githubId = 101867832;
        name = "Jan Rüggeberg";
      };
      rucadi = {
        github = "rucadi";
        githubId = 6445619;
        name = "Ruben Cano";
      };
      felschr = {
        github = "felschr";
        githubId = 3314323;
        name = "Felix Schröter";
      };
    };
  }
)
