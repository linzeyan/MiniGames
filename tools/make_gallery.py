"""Build Masterpiece Jigsaw's paintings from four museums' open-access data.

Every image comes from a museum's own API or open data, never Wikimedia:
  - The Metropolitan Museum of Art: Open Access API, `isPublicDomain` (CC0)
  - Art Institute of Chicago: public API + IIIF, `is_public_domain` (CC0);
    its image server answers the documented widths (843 and 1686 px) and
    refuses others, so a landscape painting from there ships 1686 px wide
  - Rijksmuseum: Linked Art data services + IIIF; the image's own rights
    statement is the Public Domain Mark 1.0
  - National Gallery of Art: open data on GitHub (`published_images.csv`,
    `openaccess` = 1, CC0) + IIIF
Every painter died more than 70 years ago, which the script checks too. The
titles, years and the short texts about each painting are ours.

Raw downloads (the museum's JSON and the image as served) are cached in the
main checkout's art-src/gallery/ (gitignored, not bundled); `--refresh`
fetches them again. Out: SmallGame/Resources/Gallery/ — `gallery_<id>.avif`
(long edge 2048 px), `gallery_<id>_thumb.jpg` (the wall) and
`gallery_manifest.json`. Needs `avifenc`, `avifdec` and `ssimulacra2` on PATH
(`brew install libavif jpeg-xl`).

    python3 -I tools/make_gallery.py [--refresh]
"""
import csv
import io
import json
import os
import subprocess
import sys
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from PIL import Image, ImageCms

HERE = os.path.dirname(os.path.abspath(__file__))
# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(HERE, "../SmallGame/Resources/Gallery/")
RAW = os.path.join(HERE, "../art-src/gallery/")
HEADERS = {"User-Agent": "smallgame-tools/1.0", "AIC-User-Agent": "smallgame-tools"}

LONG_EDGE = 2048
AIC_WIDTH = 1686
THUMB_EDGE = 360
TARGET_BYTES = 640_000
AVIF_CEILING = 80
# Works whose painters died after this year are not in the public domain
# everywhere the app ships (life + 70).
LAST_DEATH_YEAR = 2026 - 71

NGA_IMAGES = "https://raw.githubusercontent.com/NationalGalleryOfArt/opendata/main/data/published_images.csv"

MUSEUMS = {
    "met": {"zh": "大都會藝術博物館（紐約）", "en": "The Metropolitan Museum of Art, New York"},
    "aic": {"zh": "芝加哥藝術博物館", "en": "The Art Institute of Chicago"},
    "rijks": {"zh": "荷蘭國家博物館（阿姆斯特丹）", "en": "Rijksmuseum, Amsterdam"},
    "nga": {"zh": "美國國家藝廊（華盛頓）", "en": "National Gallery of Art, Washington"},
}
LICENSES = {
    "CC0": "https://creativecommons.org/publicdomain/zero/1.0/",
    "PDM": "https://creativecommons.org/publicdomain/mark/1.0/",
}

# id, museum, object, died, title zh/en, artist zh/en, year zh/en, about zh/en.
# The order is the wall's order.
PAINTINGS = [
    ("wheat_cypresses", "met", "436535", 1890,
     "麥田與柏樹", "Wheat Field with Cypresses", "梵谷", "Vincent van Gogh", "1889 年", "1889",
     "1889 年夏天，梵谷住在法國南部聖雷米的療養院時畫下這片麥田。他在信裡說柏樹的線條和比例像埃及方尖碑一樣美。"
     "翻滾的雲和起伏的麥浪，都是用厚厚的顏料一筆一筆堆出來的。",
     "Van Gogh painted this wheat field in the summer of 1889, while staying at the asylum in Saint-Rémy in "
     "southern France. In a letter he called the cypress as beautiful in line and proportion as an Egyptian "
     "obelisk. The rolling clouds and swaying wheat are built up stroke by stroke in thick paint."),
    ("sunflowers", "met", "436524", 1890,
     "向日葵", "Sunflowers", "梵谷", "Vincent van Gogh", "1887 年", "1887",
     "1887 年梵谷還住在巴黎時，畫了幾張剪下來的向日葵。花瓣已經開始捲曲、乾枯，在他筆下卻像火焰一樣。"
     "隔年搬到法國南部的阿爾，他才畫出那一系列插在花瓶裡的向日葵。",
     "In 1887, while still living in Paris, van Gogh painted a few studies of cut sunflowers. Their petals are "
     "already curling and drying, yet he made them flicker like flames. The famous vases of sunflowers came a "
     "year later, after he moved to Arles in the south of France."),
    ("irises", "met", "436528", 1890,
     "鳶尾花", "Irises", "梵谷", "Vincent van Gogh", "1890 年", "1890",
     "1890 年 5 月，梵谷離開聖雷米療養院之前畫了這瓶鳶尾花。背景原本是粉紅色，顏料褪色之後，現在看起來接近白色。"
     "紫色的花和黃色的桌面互相襯托，是他很喜歡的對比色。",
     "Van Gogh painted this bouquet of irises in May 1890, just before he left the asylum at Saint-Rémy. The "
     "background was pink when he painted it; the pigment has faded, so it now looks almost white. The purple "
     "flowers against the yellow table were a contrast of colors he loved."),
    ("great_wave", "met", "45434", 1849,
     "神奈川沖浪裏", "Under the Wave off Kanagawa (The Great Wave)", "葛飾北齋", "Katsushika Hokusai",
     "約 1830–32 年", "c. 1830–32",
     "這是《富嶽三十六景》系列的一張木刻版畫。巨浪像爪子一樣撲向三艘小船，遠方的富士山反而顯得很小。"
     "版畫可以印很多張，所以世界上好幾間博物館都收藏了這幅畫。",
     "This woodblock print comes from the series Thirty-six Views of Mount Fuji. A huge wave claws at three "
     "boats, while Mount Fuji looks tiny in the distance. Prints were made in many copies, so several museums "
     "around the world own one."),
    ("red_fuji", "met", "36490", 1849,
     "凱風快晴", "South Wind, Clear Sky (Red Fuji)", "葛飾北齋", "Katsushika Hokusai", "約 1830–32 年", "c. 1830–32",
     "同樣出自《富嶽三十六景》。夏末秋初的清晨吹起南風，天空放晴，朝陽把富士山照得一片通紅。"
     "整張畫只用了幾種顏色，卻讓人一眼就認得出來。",
     "Also from Thirty-six Views of Mount Fuji. On a clear morning at the end of summer, a southern breeze has "
     "swept the sky clean and the rising sun turns the mountain red. Only a few colors are used, yet the "
     "picture is known at a glance."),
    ("water_pitcher", "met", "437881", 1675,
     "持水壺的少女", "Young Woman with a Water Pitcher", "維梅爾", "Johannes Vermeer", "約 1662 年", "c. 1662",
     "光從左邊的窗戶照進來，落在白色頭巾、銅水壺和盆子上。維梅爾一生留下的畫不到四十幅，"
     "這是最早進入美國收藏的一幅。",
     "Light from the window on the left falls on the white headscarf, the brass pitcher and the basin. "
     "Fewer than forty paintings by Vermeer survive, and this was the first to enter an American collection."),
    ("harvesters", "met", "435809", 1569,
     "收割者", "The Harvesters", "老彼得‧布勒哲爾", "Pieter Bruegel the Elder", "1565 年", "1565",
     "這是一組描繪一年四季的六幅畫之一，現在只剩五幅。農夫們割下金黃的麥子，在梨樹下吃午餐、打盹。"
     "遠方的村莊和港口一路延伸到天邊。",
     "One of a set of six paintings of the seasons, of which five survive. Farmhands cut the golden wheat, "
     "then eat lunch and nap under a pear tree. Villages and a harbor stretch away to the horizon."),
    ("aristotle", "met", "437394", 1669,
     "亞里斯多德與荷馬半身像", "Aristotle with a Bust of Homer", "林布蘭", "Rembrandt van Rijn", "1653 年", "1653",
     "這幅畫是西西里的一位收藏家向林布蘭訂製的。古希臘哲學家亞里斯多德把手放在詩人荷馬的半身像上，"
     "身上的金鍊掛著他的學生亞歷山大大帝的肖像。",
     "A collector in Sicily ordered this painting from Rembrandt. The Greek philosopher Aristotle rests his hand "
     "on a bust of the poet Homer, and the gold chain he wears carries a portrait of his pupil, Alexander the "
     "Great."),
    ("washington", "met", "11417", 1868,
     "華盛頓橫渡德拉瓦河", "Washington Crossing the Delaware", "洛伊茨", "Emanuel Leutze", "1851 年", "1851",
     "畫的是 1776 年聖誕夜，華盛頓帶著部隊渡過結冰的德拉瓦河，隔天在特倫頓打了勝仗。"
     "這幅畫寬超過六公尺，是在德國杜塞道夫畫的。船上那面星條旗其實是隔年才出現的。",
     "On Christmas night in 1776, George Washington led his troops across the icy Delaware River and won the "
     "Battle of Trenton the next morning. The canvas, more than six meters wide, was painted in Düsseldorf, "
     "Germany. The Stars and Stripes in the boat had not actually been adopted yet."),
    ("socrates", "met", "436105", 1825,
     "蘇格拉底之死", "The Death of Socrates", "大衛", "Jacques-Louis David", "1787 年", "1787",
     "西元前 399 年，哲學家蘇格拉底被判死刑。他伸手去接毒藥杯，另一隻手還指著天，跟學生談靈魂不朽。"
     "床尾低頭坐著的老人，是他的學生柏拉圖。",
     "In 399 BC the philosopher Socrates was sentenced to death. He reaches for the cup of hemlock while his "
     "other hand points upward as he talks about the immortality of the soul. The old man sitting with bowed "
     "head at the foot of the bed is his student Plato."),
    ("madame_x", "met", "12127", 1925,
     "X 夫人", "Madame X", "沙金", "John Singer Sargent", "1883–84 年", "1883–84",
     "畫中是住在巴黎的高特侯夫人。1884 年在巴黎沙龍展出時，原本一邊的肩帶滑落在手臂上，引起一陣非議，"
     "沙金後來把肩帶改畫回肩上，不久就搬到倫敦。",
     "The sitter is Madame Gautreau, a fixture of Paris society. When the portrait was shown at the 1884 "
     "Paris Salon, one strap had slipped off her shoulder and it caused a scandal. Sargent later repainted the "
     "strap in place and soon moved to London."),
    ("dance_class", "met", "438817", 1917,
     "舞蹈課", "The Dance Class", "竇加", "Edgar Degas", "1874 年", "1874",
     "竇加最愛畫芭蕾舞者，不是在舞台上，而是在排練和休息的時候。拄著手杖的老師是有名的舞蹈大師佩羅。"
     "仔細看，有的女孩在抓背、有的在整理裙子。",
     "Degas loved to paint ballet dancers — not on stage, but rehearsing and resting. The teacher leaning on "
     "his stick is the famous ballet master Jules Perrot. Look closely: one girl scratches her back, another "
     "fixes her skirt."),
    ("cypresses", "met", "437980", 1890,
     "柏樹", "Cypresses", "梵谷", "Vincent van Gogh", "1889 年", "1889",
     "1889 年 6 月，梵谷在聖雷米寫信給弟弟西奧，說柏樹一直在他心頭，想像畫向日葵那樣好好畫它們。"
     "高大的柏樹像一團往上捲的綠色火焰，天上還掛著一彎細細的月亮。",
     "In June 1889, at Saint-Rémy, van Gogh wrote to his brother Theo that the cypresses were always on his "
     "mind and that he wanted to make something of them, as he had of the sunflowers. The tall trees rise "
     "like a green flame, with a thin crescent moon in the sky."),
    ("roses", "met", "436534", 1890,
     "玫瑰", "Roses", "梵谷", "Vincent van Gogh", "1890 年", "1890",
     "梵谷離開聖雷米療養院前，同時畫了幾瓶鳶尾花和這瓶玫瑰。花原本是粉紅色的，顏料褪色後變成了白色，"
     "綠色的背景反而讓花瓣顯得更亮。",
     "Just before he left the asylum at Saint-Rémy, van Gogh painted vases of irises and this bouquet of roses. "
     "The flowers were pink when he painted them; the pigment has faded to white, and the green background "
     "makes the petals look brighter still."),
    ("arlesienne", "met", "436529", 1890,
     "阿爾的女人", "L'Arlésienne: Madame Joseph-Michel Ginoux", "梵谷", "Vincent van Gogh", "1888–89 年",
     "1888–89",
     "畫中是梵谷在阿爾的鄰居吉努太太。1888 年 11 月，梵谷和來訪的高更一起替她畫像，梵谷在信裡說，"
     "這張畫只花了一個鐘頭。黃色的背景和深色衣服形成強烈的對比。",
     "The sitter is Madame Ginoux, van Gogh's neighbor in Arles. In November 1888 he and his visiting friend "
     "Paul Gauguin portrayed her together; van Gogh wrote that he had dashed this one off in an hour. Her dark "
     "dress stands out sharply against the yellow background."),
    ("lute", "met", "437880", 1675,
     "彈魯特琴的少女", "Young Woman with a Lute", "維梅爾", "Johannes Vermeer", "約 1662–63 年", "c. 1662–63",
     "少女一邊調著魯特琴的弦，一邊望向窗外，好像在等什麼人。牆上掛著一張歐洲地圖，"
     "桌上和地上散著樂譜，維梅爾又一次把窗邊的光畫得又柔又靜。",
     "A young woman tunes her lute while gazing out of the window, as if waiting for someone. A map of Europe "
     "hangs on the wall and songbooks lie on the table and floor. Once again Vermeer paints the soft, quiet "
     "light of a window."),
    ("toledo", "met", "436575", 1614,
     "托雷多風景", "View of Toledo", "葛雷柯", "El Greco (Domenikos Theotokopoulos)", "約 1599–1600 年",
     "c. 1599–1600",
     "葛雷柯生在希臘的克里特島，後半生住在西班牙的托雷多。這是他留下的兩幅風景畫之一，"
     "他把城裡的建築挪動了位置，讓暴風雨前的天空和綠色山丘更有戲劇性。",
     "El Greco was born on the Greek island of Crete and spent the second half of his life in Toledo, Spain. "
     "This is one of his only two surviving landscapes. He moved some of the city's buildings around so that "
     "the stormy sky and green hills feel even more dramatic."),
    ("juan_de_pareja", "met", "437869", 1660,
     "胡安‧德‧帕雷哈", "Juan de Pareja", "維拉斯奎茲", "Diego Velázquez", "1650 年", "1650",
     "畫中是維拉斯奎茲的助手帕雷哈，他原本是奴隸，同一年獲得自由，後來自己也成了畫家。"
     "1650 年這幅肖像在羅馬的萬神殿展出，看過的人都說它像活人一樣。",
     "The sitter is Juan de Pareja, Velázquez's assistant. He had been enslaved; he was freed that same year "
     "and later became a painter himself. When the portrait was shown at the Pantheon in Rome in 1650, people "
     "said it looked alive."),
    ("red_boy", "met", "436545", 1828,
     "曼努埃爾‧奧索里奧", "Manuel Osorio Manrique de Zuñiga", "哥雅", "Francisco de Goya", "1787–88 年",
     "1787–88",
     "穿紅衣的小男孩是西班牙一位伯爵的兒子。他用繩子牽著一隻喜鵲，喜鵲嘴裡叼著哥雅的名片；"
     "旁邊的籠子裡有小鳥，三隻貓正目不轉睛地盯著那隻喜鵲。",
     "The boy in red is the son of a Spanish count. He holds a pet magpie on a string, and the bird carries "
     "Goya's own calling card in its beak. Finches sit in a cage nearby, and three cats stare hard at the "
     "magpie."),
    ("horse_fair", "met", "435702", 1899,
     "馬市", "The Horse Fair", "羅莎‧博納爾", "Rosa Bonheur", "1852–55 年", "1852–55",
     "這是巴黎的馬市，工人牽著高大的駿馬繞場展示。博納爾為了畫它，一年半裡每週去馬市寫生兩次，"
     "還換上男裝，免得在人群裡引人注目。畫布寬超過五公尺。",
     "This is the horse market in Paris, where grooms parade powerful horses around the ring. To paint it, "
     "Bonheur went to sketch there twice a week for a year and a half, dressed in men's clothes so she would "
     "not stand out in the crowd. The canvas is more than five meters wide."),
    ("heart_andes", "met", "10481", 1900,
     "安地斯山之心", "Heart of the Andes", "丘奇", "Frederic Edwin Church", "1859 年", "1859",
     "丘奇兩次到南美洲的厄瓜多旅行，把一路上的山、瀑布和森林組合成這一幅。1859 年在紐約展出時，"
     "觀眾要買票入場，有人還帶望遠鏡來看畫裡的小鳥和葉子。",
     "Church traveled twice to Ecuador in South America and combined its mountains, waterfalls and forests "
     "into this one view. When it was shown in New York in 1859, visitors paid admission, and some brought "
     "opera glasses to study the tiny birds and leaves."),
    ("oxbow", "met", "10497", 1848,
     "牛軛湖", "View from Mount Holyoke (The Oxbow)", "柯爾", "Thomas Cole", "1836 年", "1836",
     "從麻州的霍利約克山往下看，康乃狄克河在田野間繞出一個大彎。左邊還在下暴雨，右邊已經放晴。"
     "仔細找，柯爾把自己也畫進去了，一個很小的人正坐在畫架前。",
     "From Mount Holyoke in Massachusetts, the Connecticut River makes a great loop through the fields. A "
     "storm still rages on the left while the right has cleared. Look closely: Cole painted himself in, a tiny "
     "figure sitting at his easel."),
    ("rocky_mountains", "met", "10154", 1902,
     "洛磯山脈，蘭德峰", "The Rocky Mountains, Lander's Peak", "比爾施塔特", "Albert Bierstadt", "1863 年",
     "1863",
     "1859 年比爾施塔特跟著探險隊往美國西部走，畫了許多速寫，回到紐約後畫成這幅巨大的風景。"
     "雪山下有瀑布和湖，前景是原住民肖肖尼族的營地。",
     "In 1859 Bierstadt joined an expedition to the American West and filled sketchbooks along the way; back "
     "in New York he turned them into this huge landscape. Below the snowy peaks lie a waterfall and a lake, "
     "and in front is a Shoshone camp."),
    ("northeaster", "met", "11130", 1910,
     "東北風", "Northeaster", "荷馬", "Winslow Homer", "1895 年", "1895",
     "荷馬晚年住在美國緬因州的海邊，天天看著大浪打上岩岸。這幅畫原本有兩個穿雨衣的人，"
     "他後來把人塗掉，只留下浪花、礁石和灰色的天空。",
     "In his later years Homer lived on the coast of Maine and watched the waves break on the rocks every day. "
     "This painting once had two figures in oilskins; he later painted them out, leaving only spray, rock and "
     "gray sky."),
    ("snap_whip", "met", "11140", 1910,
     "甩鞭子", "Snap the Whip", "荷馬", "Winslow Homer", "1872 年", "1872",
     "下課時間，孩子們手牽手跑成一長串，前面的人一停一轉，最尾端的人就會被甩出去，這就是「甩鞭子」遊戲。"
     "後面那棟紅色小房子是鄉下的一間教室學校。",
     "At recess, children run hand in hand in a long line; when the leader stops and turns, the ones at the "
     "end get flung off. That is the game called snap the whip. The little red building behind them is a "
     "one-room country schoolhouse."),
    ("charpentier", "met", "438815", 1919,
     "夏龐蒂埃夫人與孩子", "Madame Georges Charpentier and Her Children", "雷諾瓦", "Pierre-Auguste Renoir",
     "1878 年", "1878",
     "夏龐蒂埃夫人是巴黎出版商的太太，家裡常有作家和畫家來聚會。女兒喬潔特坐在大黑白狗身上，"
     "旁邊的弟弟照當時的習慣也穿著裙子。這幅畫 1879 年在巴黎沙龍展出，讓雷諾瓦一舉成名。",
     "Madame Charpentier was the wife of a Paris publisher, and writers and painters often gathered at her "
     "home. Her daughter Georgette sits on the big black-and-white dog; her little brother, as was the custom "
     "then, wears a dress too. Shown at the 1879 Paris Salon, the picture made Renoir's name."),
    ("lavoisier", "met", "436106", 1825,
     "拉瓦節夫婦", "Antoine Laurent Lavoisier and His Wife", "大衛", "Jacques-Louis David", "1788 年", "1788",
     "拉瓦節是現代化學之父，他的太太瑪麗—安妮是得力助手，幫他做實驗紀錄、替他的書畫插圖，"
     "還跟大衛學過畫。桌上和地上擺的是他做實驗用的玻璃器材。",
     "Lavoisier is called the father of modern chemistry. His wife Marie-Anne was his partner: she kept the "
     "lab notes, drew the plates for his book, and even studied drawing with David. The glass on the table and "
     "floor is his laboratory equipment."),
    ("labille_guiard", "met", "436840", 1803,
     "與兩名學生的自畫像", "Self-Portrait with Two Pupils", "拉比耶－吉雅爾",
     "Adélaïde Labille-Guiard", "1785 年", "1785",
     "拉比耶－吉雅爾是最早進入法國皇家美術學院的女性之一。她把自己畫在畫架前，身後站著兩名女學生，"
     "用這幅畫告訴大家：女性也能當畫家，也能教畫。",
     "Labille-Guiard was one of the first women admitted to the French Royal Academy of painting. She shows "
     "herself at the easel with two of her women pupils behind her — a picture that tells everyone women can "
     "be painters, and teachers of painting too."),
    ("mada_primavesi", "met", "436819", 1918,
     "瑪達‧普里馬韋西", "Mäda Primavesi", "克林姆", "Gustav Klimt", "1912–13 年", "1912–13",
     "畫中是維也納一位銀行家九歲的女兒瑪達。她雙腳站穩、一手叉腰，神情很有自信。"
     "克林姆在她四周畫滿了花朵、小鳥和鮮豔的圖案，像一張花毯。",
     "This is Mäda, the nine-year-old daughter of a Viennese banker. She stands with her feet planted and a "
     "hand on her hip, looking very sure of herself. Klimt surrounded her with flowers, birds and bright "
     "patterns, like a carpet of blossoms."),
    ("sainte_victoire", "met", "435877", 1906,
     "聖維克多山", "Mont Sainte-Victoire and the Viaduct of the Arc River Valley", "塞尚", "Paul Cézanne",
     "1882–85 年", "1882–85",
     "聖維克多山在塞尚的家鄉，法國南部的艾克斯附近。他一輩子畫這座山畫了幾十次。"
     "這一幅從松樹間望出去，可以看到山谷裡的鐵路高架橋和一塊塊田地。",
     "Mont Sainte-Victoire rises near Cézanne's hometown of Aix-en-Provence in southern France, and he painted "
     "it dozens of times. Here we look through the pines across the valley to a railway viaduct and a "
     "patchwork of fields."),
    ("circus_sideshow", "met", "437654", 1891,
     "馬戲團的招攬表演", "Circus Sideshow", "秀拉", "Georges Seurat", "1887–88 年", "1887–88",
     "這是秀拉第一幅夜景。馬戲團在帳篷外演一小段免費表演，吸引路人買票進場。"
     "站在中間吹長號的樂手，在煤氣燈下被一顆顆小色點畫得朦朦朧朧。",
     "Seurat's first night scene. Outside the tent, the circus puts on a short free show to tempt passersby "
     "to buy tickets. The trombone player in the middle glows hazily under the gaslights, built from countless "
     "tiny dots of color."),
    ("dancers_barre", "met", "436139", 1917,
     "扶桿練習的舞者", "Dancers Practicing at the Barre", "竇加", "Edgar Degas", "1877 年", "1877",
     "兩位舞者一左一右，抬起一樣的腿、擺出一樣的姿勢，像鏡子照出來的一樣。"
     "左下角的澆水壺是用來在地板灑水、壓住灰塵的。",
     "Two dancers lift the same leg in the same pose, like reflections in a mirror. The watering can in the "
     "lower left was used to sprinkle the floor and keep the dust down."),
    ("venice_turner", "met", "437853", 1851,
     "從教堂門廊望威尼斯", "Venice, from the Porch of Madonna della Salute", "透納",
     "Joseph Mallord William Turner", "約 1835 年", "c. 1835",
     "透納一生三次到威尼斯。他站在安康聖母教堂的門廊，望向大運河，把建築、船帆和水面都融進一片明亮的光裡。"
     "他還畫了一幅英國夜晚碼頭的畫和它配成一對。",
     "Turner visited Venice three times. From the porch of the church of Santa Maria della Salute he looks "
     "down the Grand Canal, melting buildings, sails and water into bright light. He painted a night scene of "
     "an English harbor as its companion."),
    ("joan_of_arc", "met", "435621", 1884,
     "聖女貞德", "Joan of Arc", "巴斯蒂安－勒帕吉", "Jules Bastien-Lepage", "1879 年", "1879",
     "少女貞德在家鄉的果園裡，突然聽見聖人對她說話。她伸出手扶著樹，眼神望向遠方；"
     "身後半透明的三位聖人若隱若現，好像只有她看得見。",
     "Young Joan of Arc is in her parents' orchard when she hears the voices of saints. She reaches out to a "
     "tree, her eyes far away; behind her, three saints shimmer half-transparent, as if only she can see "
     "them."),
    ("boating", "met", "436947", 1883,
     "划船", "Boating", "馬奈", "Edouard Manet", "1874 年", "1874",
     "1874 年夏天，馬奈和莫內一起在巴黎近郊的阿讓特伊作畫。畫面像日本版畫一樣大膽裁切，"
     "看不到天空和地平線，只有藍色的河水、小船和船上的兩個人。",
     "In the summer of 1874 Manet painted alongside Monet at Argenteuil, near Paris. Cropped boldly like a "
     "Japanese print, the picture shows no sky or horizon — only blue water, a boat and the two people in it."),
    ("kirifuri", "met", "55019", 1849,
     "下野黑髮山霧降瀑布", "Kirifuri Waterfall at Kurokami Mountain", "葛飾北齋", "Katsushika Hokusai",
     "約 1832 年", "c. 1832",
     "出自北齋的《諸國瀑布巡覽》系列。霧降瀑布在日光附近，北齋把水流畫成一條條分岔的藍白色水柱，"
     "像樹根又像手指；山腳下有幾個旅人抬頭看得出神。",
     "From Hokusai's series A Tour of Waterfalls in Various Provinces. The Kirifuri Falls are near Nikkō; "
     "Hokusai drew the water as branching blue-and-white strands, like roots or fingers, while travelers at "
     "the bottom stare up in wonder."),
    ("ejiri", "met", "36493", 1849,
     "駿州江尻", "Ejiri in Suruga Province", "葛飾北齋", "Katsushika Hokusai", "約 1830–32 年", "c. 1830–32",
     "出自《富嶽三十六景》。一陣強風吹過田間小路，旅人抓緊斗笠、彎著腰前進，紙張和帽子被吹上了天。"
     "遠方的富士山只用一條細線勾出來。",
     "From Thirty-six Views of Mount Fuji. A sudden gust sweeps across a country path; travelers clutch their "
     "hats and bend into the wind as papers and a hat fly into the sky. Far off, Mount Fuji is drawn with a "
     "single thin line."),
    ("sudden_shower", "met", "37094", 1858,
     "大橋安宅驟雨", "Sudden Shower over Shin-Ōhashi Bridge and Atake", "歌川廣重", "Utagawa Hiroshige",
     "1857 年", "1857",
     "出自廣重晚年的《名所江戶百景》。夏天的午後突然下起大雨，橋上的行人撐傘、披蓑衣匆匆跑過。"
     "1887 年梵谷在巴黎用油畫臨摹過這張版畫。",
     "From Hiroshige's late series One Hundred Famous Views of Edo. A summer downpour catches people on the "
     "bridge, who hurry across under umbrellas and straw capes. In 1887 van Gogh copied this print in oil "
     "paint in Paris."),
    ("cezanne_apples", "met", "435882", 1906,
     "蘋果與報春花", "Still Life with Apples and a Pot of Primroses", "塞尚", "Paul Cézanne", "約 1890 年",
     "c. 1890",
     "塞尚說過想「用一顆蘋果震驚巴黎」。他畫靜物畫得很慢，常常一擺就是好幾天。"
     "白色桌巾上的蘋果每一顆都很飽滿，好像伸手就拿得到。",
     "Cézanne once said he wanted to astonish Paris with an apple. He painted still lifes slowly, often "
     "leaving an arrangement set up for days. Every apple on the white cloth looks round and solid enough to "
     "pick up."),
    ("calmady", "met", "436850", 1830,
     "卡爾馬迪家的孩子", "The Calmady Children", "勞倫斯", "Sir Thomas Lawrence", "1823 年", "1823",
     "勞倫斯是當時英國最受歡迎的肖像畫家。他把卡爾馬迪家的姊妹艾蜜莉和蘿拉畫在一個圓形裡，"
     "兩張紅撲撲的臉貼在一起，好像下一秒就要笑出聲。",
     "Lawrence was the most sought-after portrait painter in Britain. He set the Calmady sisters, Emily and "
     "Laura Anne, inside a circle, their rosy cheeks pressed together as if they are about to burst out "
     "laughing."),
    ("love_letter_fragonard", "met", "436322", 1806,
     "情書", "The Love Letter", "福拉哥納爾", "Jean Honoré Fragonard", "1770 年代初", "early 1770s",
     "一位年輕女子坐在書桌前，手裡拿著一束花和夾在花裡的信，轉頭對我們露出神秘的微笑。"
     "福拉哥納爾用流暢的筆觸畫出閃亮的絲綢衣裳，椅子上還趴著一隻小狗。",
     "A young woman at her writing desk holds a bouquet with a letter tucked inside, and turns to us with a "
     "secretive smile. Fragonard's flowing brushwork makes her silk dress shimmer, and a little dog lies on "
     "the chair."),
    ("grande_jatte", "aic", "27992", 1891,
     "大碗島的星期天下午", "A Sunday on La Grande Jatte — 1884", "秀拉", "Georges Seurat", "1884–86 年", "1884–86",
     "大碗島是巴黎塞納河上的小島，週末大家都來這裡散步、釣魚。秀拉花了兩年，用無數個純色小點畫出這幅畫，"
     "站遠一點看，小點就會在眼睛裡混成顏色。",
     "La Grande Jatte is an island in the Seine near Paris, where people came to stroll and fish on weekends. "
     "Seurat spent two years painting it in countless small dots of pure color, which blend together in the "
     "eye when you step back."),
    ("bedroom", "aic", "28560", 1890,
     "在阿爾的臥室", "The Bedroom", "梵谷", "Vincent van Gogh", "1889 年", "1889",
     "這是梵谷在法國阿爾「黃色小屋」裡的臥室。他很喜歡這個構圖，一共畫了三個版本，這一幅是第二版。"
     "歪斜的牆角和鮮豔的顏色，讓小房間看起來溫暖又安靜。",
     "This is van Gogh's bedroom in the Yellow House in Arles. He liked the picture so much that he painted "
     "three versions; this is the second. The tilted corners and bright colors make the little room feel warm "
     "and restful."),
    ("water_lilies", "aic", "16568", 1926,
     "睡蓮", "Water Lilies", "莫內", "Claude Monet", "1906 年", "1906",
     "莫內在吉維尼的家挖了一座池塘，種滿睡蓮，之後二十多年一直畫它，總共畫了約兩百五十幅。"
     "這幅畫裡看不到岸邊，只有水面、花和倒映的天空。",
     "Monet dug a pond at his home in Giverny, filled it with water lilies, and painted it for more than "
     "twenty years — some 250 pictures in all. In this one there is no bank at all, only water, flowers and "
     "the reflected sky."),
    ("wheatstacks", "aic", "64818", 1926,
     "麥草堆（夏末）", "Stacks of Wheat (End of Summer)", "莫內", "Claude Monet", "1890–91 年", "1890–91",
     "莫內家附近的田裡堆著麥草堆，他在不同季節、不同時辰一畫再畫，留下二十五幅。"
     "同樣的麥草堆，在夏末的午後被陽光照得發亮。",
     "Stacks of wheat stood in a field near Monet's house, and he painted them again and again in different "
     "seasons and at different times of day — twenty-five canvases. Here the same stacks glow in a late-summer "
     "afternoon."),
    ("rainy_day", "aic", "20684", 1894,
     "巴黎街頭，雨天", "Paris Street; Rainy Day", "卡玉伯特", "Gustave Caillebotte", "1877 年", "1877",
     "十九世紀的巴黎剛拆掉舊巷子，開出寬闊的新大道。雨天裡，撐傘的行人走過濕亮的石板路口。"
     "卡玉伯特自己是畫家，也常出錢幫助印象派的朋友。",
     "Paris had just torn down old lanes to open wide new boulevards. On a rainy day, people with umbrellas "
     "cross a wet, shiny cobbled intersection. Caillebotte was a painter himself and often paid to support his "
     "Impressionist friends."),
    ("two_sisters", "aic", "14655", 1919,
     "兩姊妹（露台上）", "Two Sisters (On the Terrace)", "雷諾瓦", "Pierre-Auguste Renoir", "1881 年", "1881",
     "畫在巴黎近郊塞納河畔一家餐廳的露台上。雖然畫名叫「兩姊妹」，畫中的兩個人其實不是姊妹。"
     "雷諾瓦用輕快的筆觸畫出花朵、毛線和河邊的綠意。",
     "Painted on the terrace of a restaurant on the Seine just outside Paris. Despite the title, the two "
     "models were not actually sisters. Renoir's quick, light brushwork brings out the flowers, the yarn and "
     "the green riverbank."),
    ("vangogh_self", "aic", "80607", 1890,
     "自畫像", "Self-Portrait", "梵谷", "Vincent van Gogh", "1887 年", "1887",
     "梵谷沒錢請模特兒，就對著鏡子畫自己，一生畫了三十多幅自畫像。這幅是在巴黎畫的，"
     "他學了秀拉的點描，用一個個短小的色點排出臉和背景。",
     "Van Gogh couldn't afford models, so he painted himself in the mirror — more than thirty self-portraits "
     "in all. This one was painted in Paris, where he borrowed Seurat's dots and built the face and background "
     "from short dabs of color."),
    ("song_lark", "aic", "94841", 1906,
     "雲雀之歌", "The Song of the Lark", "布荷東", "Jules Breton", "1884 年", "1884",
     "天剛亮，一位赤腳的農家少女拿著鐮刀走向田裡，聽見雲雀在唱歌，忍不住停下腳步。"
     "美國作家薇拉‧凱瑟的小說《雲雀之歌》，書名就來自這幅畫。",
     "At sunrise a barefoot farm girl walks out to the fields with her sickle, then stops to listen to a lark "
     "singing. The American writer Willa Cather took the title of her novel The Song of the Lark from this "
     "painting."),
    ("normandy_train", "aic", "16571", 1926,
     "聖拉札車站", "Arrival of the Normandy Train, Gare Saint-Lazare", "莫內", "Claude Monet",
     "1877 年", "1877",
     "1877 年莫內獲准在巴黎的聖拉札車站裡作畫，一連畫了十幾幅。火車頭噴出的白煙和蒸汽，"
     "在玻璃屋頂下翻騰，陽光從屋頂透下來，整座車站好像都在動。",
     "In 1877 Monet got permission to paint inside the Gare Saint-Lazare in Paris and made more than a dozen "
     "canvases there. Smoke and steam from the engines billow under the glass roof, and with the sunlight "
     "pouring through, the whole station seems to move."),
    ("cliff_walk", "aic", "14620", 1926,
     "普爾維爾的懸崖散步", "Cliff Walk at Pourville", "莫內", "Claude Monet", "1882 年", "1882",
     "1882 年莫內在法國北部諾曼第海岸的小村普爾維爾住了一個夏天。兩個人站在開滿野花的崖頂，"
     "海風吹過草叢，海面上散著點點白帆。",
     "In 1882 Monet spent a summer at Pourville, a village on the Normandy coast of northern France. Two "
     "figures stand on a cliff covered in wildflowers, the sea wind ripples the grass, and white sails dot "
     "the water."),
    ("acrobats", "aic", "81558", 1919,
     "費南多馬戲團的特技少女", "Acrobats at the Cirque Fernando", "雷諾瓦", "Pierre-Auguste Renoir",
     "1879 年", "1879",
     "畫中是巴黎費南多馬戲團的兩姊妹，她們是團裡的特技演員。表演結束後，觀眾把柳橙丟進場中當作獎賞，"
     "姊姊抱著滿懷的柳橙，向觀眾答禮。",
     "The two girls are sisters who performed as acrobats at the Cirque Fernando in Paris. After the act, the "
     "audience tossed oranges into the ring as a reward, and the older sister holds an armful of them as she "
     "takes her bow."),
    ("equestrienne", "aic", "16146", 1901,
     "馬戲團的女騎士", "Equestrienne (At the Cirque Fernando)", "羅特列克",
     "Henri de Toulouse-Lautrec", "1887–88 年", "1887–88",
     "羅特列克從小就愛看馬戲。圓形表演場的弧線從畫面一角斜斜劃過，馬背上站著女騎士，"
     "團長揮著長鞭，左邊的小丑正要跳出場外。這種大膽的構圖學自日本版畫。",
     "Toulouse-Lautrec loved the circus all his life. The curve of the ring sweeps across the picture; a rider "
     "balances on the galloping horse, the ringmaster cracks his long whip, and a clown at the left leaps out of "
     "the way. The bold layout owes much to Japanese prints."),
    ("green_center", "aic", "8987", 1944,
     "有綠色中心的畫", "Painting with Green Center", "康丁斯基", "Vasily Kandinsky", "1913 年", "1913",
     "康丁斯基是最早畫抽象畫的畫家之一。他相信顏色和形狀就像音樂的音符，不必畫出任何東西，"
     "也能讓人感受到情緒。拼拼看，中間那塊綠色像不像一個在跳動的心？",
     "Kandinsky was one of the first painters of abstract art. He believed colors and shapes work like musical "
     "notes: they can stir feelings without depicting anything at all. As you put it together, see whether the "
     "green shape in the middle seems to throb like a heart."),
    ("place_du_havre", "aic", "81551", 1903,
     "巴黎哈佛廣場", "The Place du Havre, Paris", "畢沙羅", "Camille Pissarro", "1893 年", "1893",
     "畢沙羅晚年眼睛發炎，不能在戶外吹風，就住進旅館，從窗戶往下畫巴黎的街景。"
     "車站前的廣場上，馬車、行人和街燈都化成一點一點跳動的顏色。",
     "In his later years an eye infection kept Pissarro from working outdoors, so he took hotel rooms and "
     "painted the Paris streets from the window. In the square in front of the station, carriages, people and "
     "lampposts turn into flickering touches of color."),
    ("millinery", "aic", "14572", 1917,
     "帽店", "The Millinery Shop", "竇加", "Edgar Degas", "1879–86 年", "1879–86",
     "帽架上的帽子插滿花朵和緞帶，像一束束花。坐在桌邊的女子正仔細端詳手上的帽子，"
     "她是店員還是客人？竇加沒有說，看畫的人到今天還在猜。",
     "The hats on their stands, trimmed with flowers and ribbons, look like bouquets. The woman at the table "
     "studies a hat in her hands — is she a milliner or a customer? Degas never said, and viewers still "
     "wonder."),
    ("shower_summit", "aic", "87008", 1849,
     "山下白雨", "Shower Below the Summit", "葛飾北齋", "Katsushika Hokusai", "約 1830–33 年", "c. 1830–33",
     "和《凱風快晴》一樣出自《富嶽三十六景》，構圖幾乎相同：同樣的富士山，山頂晴朗，山腳下卻烏雲密布，"
     "一道閃電劈了下來。",
     "Like Red Fuji, it comes from Thirty-six Views of Mount Fuji, and the two share almost the same layout: "
     "the same mountain, clear at the summit, while dark clouds gather at its foot and a bolt of lightning "
     "strikes."),
    ("night_watch", "rijks", "SK-C-5", 1669,
     "夜巡", "The Night Watch", "林布蘭", "Rembrandt van Rijn", "1642 年", "1642",
     "這是阿姆斯特丹民兵隊的團體肖像，隊長正要帶隊出發。其實畫的是白天，因為表面的亮光漆變暗，"
     "後來才被叫成《夜巡》。畫布高將近四公尺，是林布蘭最大的作品。",
     "A group portrait of an Amsterdam civic militia company, its captain about to march the men out. It is "
     "actually set in daylight; it got its name after the varnish darkened. Nearly four meters tall, it is "
     "Rembrandt's largest painting."),
    ("milkmaid", "rijks", "SK-A-2344", 1675,
     "倒牛奶的女僕", "The Milkmaid", "維梅爾", "Johannes Vermeer", "約 1660 年", "c. 1660",
     "一位女僕專心地把牛奶倒進陶碗裡，可能正在做麵包布丁。窗邊的光照亮了麵包、藍色圍裙和牆上的釘孔。"
     "平凡的廚房一角，被維梅爾畫得像時間停止了一樣。",
     "A maid carefully pours milk into an earthenware bowl, perhaps making bread pudding. Light from the "
     "window picks out the bread, her blue apron and the nail holes in the wall. Vermeer makes an ordinary "
     "kitchen corner feel as if time has stopped."),
    ("little_street", "rijks", "SK-A-2860", 1675,
     "小街", "The Little Street", "維梅爾", "Johannes Vermeer", "約 1658 年", "c. 1658",
     "維梅爾只畫過兩幅家鄉台夫特的街景，這是其中一幅。紅磚房前，有人在門口做針線活，"
     "孩子蹲在人行道上玩，巷子裡的女人正在洗衣服。",
     "Vermeer painted only two views of his hometown of Delft, and this is one. In front of the brick houses, "
     "a woman sews in a doorway, children kneel to play on the pavement, and a woman works in the alley."),
    ("reading_letter", "rijks", "SK-C-251", 1675,
     "讀信的藍衣女子", "Woman Reading a Letter", "維梅爾", "Johannes Vermeer", "約 1663 年", "c. 1663",
     "一位穿藍色上衣的女子站在窗邊，低頭專心讀信，嘴唇微微張開。牆上掛著荷蘭地圖，"
     "整幅畫幾乎只用藍色和淡褐色，安靜得好像能聽見翻紙的聲音。",
     "A woman in a blue jacket stands by the window, absorbed in a letter, her lips slightly parted. A map of "
     "the Netherlands hangs on the wall. Painted almost entirely in blues and soft browns, the room is so quiet "
     "you can almost hear the paper rustle."),
    ("love_letter", "rijks", "SK-A-1595", 1675,
     "情書", "The Love Letter", "維梅爾", "Johannes Vermeer", "約 1669–70 年", "c. 1669–70",
     "我們像是從門口偷看：女僕剛把一封信交給拿著魯特琴的女主人，女主人抬頭看她，有點驚訝。"
     "牆上那幅畫著平靜海面的畫，也許在暗示信裡是好消息。",
     "We peek in through a doorway: a maid has just handed a letter to her mistress, who holds a lute and looks "
     "up in surprise. The painting of a calm sea on the wall may hint that the letter brings good news."),
    ("swan", "rijks", "SK-A-4", 1652,
     "受威脅的天鵝", "The Threatened Swan", "阿瑟林", "Jan Asselijn", "約 1650 年", "c. 1650",
     "一隻天鵝張開翅膀，奮力保護巢裡的蛋，對著水邊游來的狗發出警告。"
     "1800 年，荷蘭國家博物館的前身買下的第一件作品就是這幅畫。",
     "A swan spreads its wings to guard the eggs in its nest, hissing at a dog swimming toward it. In 1800 this "
     "was the very first painting bought by the national gallery that later became the Rijksmuseum."),
    ("windmill", "rijks", "SK-C-211", 1682,
     "韋克的風車", "The Windmill at Wijk bij Duurstede", "雷斯達爾", "Jacob van Ruisdael", "約 1668–70 年",
     "c. 1668–70",
     "風車立在萊克河邊的小鎮韋克。雷斯達爾把視線壓得很低，讓風車在烏雲下顯得又高又壯，"
     "河面上有帆船，岸邊有幾個小小的行人。",
     "The windmill stands by the river Lek in the town of Wijk bij Duurstede. Ruisdael set the viewpoint low, "
     "so the mill towers tall and strong under the clouds, with a sailboat on the river and a few tiny figures "
     "on the bank."),
    ("jewish_bride", "rijks", "SK-C-216", 1669,
     "猶太新娘", "The Jewish Bride", "林布蘭", "Rembrandt van Rijn", "約 1665–69 年", "c. 1665–69",
     "畫名是後人取的，畫中這對夫妻是誰，到今天都還不確定。林布蘭用很厚的顏料堆出男子金色的衣袖，"
     "梵谷看過之後說，願意少活十年，換在這幅畫前坐上兩個星期。",
     "The title was given long after Rembrandt's time, and no one knows for sure who the couple are. "
     "Rembrandt built up the man's golden sleeve in thick paint. After seeing it, van Gogh said he would give "
     "ten years of his life to sit in front of it for two weeks."),
    ("syndics", "rijks", "SK-C-6", 1669,
     "布商公會的理事", "The Syndics of the Drapers' Guild", "林布蘭", "Rembrandt van Rijn", "1662 年", "1662",
     "這五位理事負責檢查阿姆斯特丹的布料染得好不好，後面戴無邊帽的是僕人。"
     "他們正在開會，一起抬頭看過來，好像我們剛推門走進房間。",
     "These five officials checked the quality of dyed cloth in Amsterdam; the man without a hat behind them "
     "is their servant. They are in the middle of a meeting and all look up at once, as if we have just "
     "walked into the room."),
    ("white_kimono", "rijks", "SK-A-3584", 1923,
     "穿白色和服的少女", "Girl in a White Kimono", "布賴特納", "George Hendrik Breitner", "1894 年", "1894",
     "十九世紀末，日本的和服和版畫在歐洲很流行。布賴特納請一位阿姆斯特丹少女穿上和服，"
     "畫了一系列作品，這是其中一幅。白色和服上的花紋，畫得像真的絲綢一樣。",
     "In the late 1800s, Japanese kimonos and prints were all the rage in Europe. Breitner asked a young "
     "Amsterdam woman to pose in a kimono and painted a whole series; this is one of them. The patterns on the "
     "white silk look real enough to touch."),
    ("girl_blue", "rijks", "SK-A-3064", 1662,
     "穿藍衣的女孩", "Portrait of a Girl Dressed in Blue", "費斯普朗克", "Johannes Cornelisz Verspronck",
     "1641 年", "1641",
     "費斯普朗克是荷蘭哈倫的肖像畫家。小女孩穿著華麗的藍色禮服，手裡拿著鴕鳥羽毛扇，"
     "站得端端正正，表情卻有點害羞。",
     "Verspronck was a portrait painter in Haarlem, in the Netherlands. The little girl wears a splendid blue "
     "dress and holds an ostrich-feather fan; she stands very properly, yet looks a little shy."),
    ("parasol", "nga", "61379", 1926,
     "撐陽傘的女人", "Woman with a Parasol – Madame Monet and Her Son", "莫內", "Claude Monet", "1875 年", "1875",
     "畫的是莫內的妻子卡蜜兒和兒子尚，在巴黎近郊阿讓特伊的山坡上散步。從低處往上看，"
     "風吹動白色的裙子和面紗，好像一陣風就是一瞬間。",
     "Monet's wife Camille and their son Jean out for a walk on a hillside at Argenteuil, near Paris. Seen "
     "from below, her white dress and veil ripple in the breeze, catching a single passing moment."),
    ("ginevra", "nga", "50724", 1519,
     "吉內薇拉‧班琪", "Ginevra de' Benci", "達文西", "Leonardo da Vinci", "約 1474–78 年", "c. 1474/1478",
     "這是美洲唯一一幅達文西的油畫。畫中是佛羅倫斯的少女吉內薇拉，她身後的杜松在義大利文叫 ginepro，"
     "和她的名字發音相近。畫板下方曾經被裁掉一截。",
     "This is the only painting by Leonardo in the Americas. It shows Ginevra, a young woman of Florence; the "
     "juniper behind her, ginepro in Italian, is a play on her name. The bottom of the panel was cut off at "
     "some point."),
    ("footbridge", "nga", "74796", 1926,
     "日本橋", "The Japanese Footbridge", "莫內", "Claude Monet", "1899 年", "1899",
     "莫內喜歡日本版畫，在吉維尼的睡蓮池上蓋了一座日本式的拱橋。綠色的橋、垂柳和睡蓮把畫面填得滿滿的，"
     "這座橋後來畫了十幾次。",
     "Monet loved Japanese prints and built a Japanese-style arched bridge over his water-lily pond at "
     "Giverny. The green bridge, the willows and the lilies fill the whole canvas; he went on to paint the "
     "bridge more than a dozen times."),
    ("red_hat", "nga", "60", 1675,
     "戴紅帽的女孩", "Girl with the Red Hat", "維梅爾", "Johannes Vermeer", "約 1669 年", "c. 1669",
     "這是維梅爾最小的畫之一，比一本書還小，也是他唯一畫在木板上的作品。"
     "美術館用 X 光檢查時發現，下面原本畫著一個倒過來的男人肖像。",
     "One of Vermeer's smallest paintings — smaller than a book — and his only one on a wooden panel. When the "
     "museum examined it with X-rays, they found a portrait of a man, upside down, painted underneath."),
    ("lady_writing", "nga", "46437", 1675,
     "寫信的女子", "A Lady Writing", "維梅爾", "Johannes Vermeer", "約 1665 年", "c. 1665",
     "女子正拿著羽毛筆寫信，抬起頭對我們微笑，好像被打斷了。"
     "她身上這件鑲白貂毛的黃色外套，在維梅爾好幾幅畫裡都出現過。",
     "A woman writing with a quill pen looks up and smiles at us, as if we have interrupted her. Her yellow "
     "jacket trimmed with ermine appears in several of Vermeer's paintings."),
    ("vangogh_self_1889", "nga", "106382", 1890,
     "手持調色盤的自畫像", "Self-Portrait", "梵谷", "Vincent van Gogh", "1889 年", "1889",
     "1889 年 9 月，梵谷在聖雷米的療養院裡畫下這幅自畫像。他拿著調色盤和畫筆，"
     "好像在告訴大家：不管生了什麼病，我還是畫家。藍色的筆觸在背景裡打著漩渦。",
     "Van Gogh painted this self-portrait in September 1889 at the asylum in Saint-Rémy. He holds his palette "
     "and brushes, as if to say that whatever his illness, he is still a painter. Blue brushstrokes swirl in "
     "the background."),
    ("farmhouse", "nga", "52178", 1890,
     "普羅旺斯的農舍", "Farmhouse in Provence", "梵谷", "Vincent van Gogh", "1888 年", "1888",
     "1888 年夏天，梵谷在阿爾郊外畫下這座農舍。金黃的麥田配上紅花和綠草、藍天配上橘色的屋頂，"
     "他刻意把互補色放在一起，讓顏色亮得像會發光。",
     "Van Gogh painted this farmhouse outside Arles in the summer of 1888. Golden wheat with red flowers and "
     "green grass, blue sky with orange roofs: he deliberately set complementary colors side by side so they "
     "seem to glow."),
    ("rouen", "nga", "46654", 1926,
     "盧昂大教堂（陽光）", "Rouen Cathedral, West Façade, Sunlight", "莫內", "Claude Monet", "1894 年",
     "1894",
     "莫內在盧昂大教堂對面租了房間，從早到晚對著同一面牆畫，一共畫了三十多幅。"
     "這一幅是陽光下的教堂，石頭的顏色被光照得又暖又亮，像融化了一樣。",
     "Monet rented rooms across from Rouen Cathedral and painted the same façade from morning to evening — "
     "more than thirty canvases in all. In this one the sun warms the stone until it seems to melt into light."),
    ("parliament", "nga", "46523", 1926,
     "國會大廈，夕陽", "The Houses of Parliament, Sunset", "莫內", "Claude Monet", "1903 年", "1903",
     "莫內很喜歡倫敦的霧。他從泰晤士河對岸的醫院露台畫國會大廈，夕陽穿過霧氣，"
     "把建築染成紫色的剪影，河面上閃著橘紅色的光。",
     "Monet loved London's fog. He painted the Houses of Parliament from a hospital terrace across the "
     "Thames; the setting sun pierces the haze, turning the building into a purple silhouette and the river "
     "into flickers of orange."),
    ("vetheuil", "nga", "52189", 1926,
     "維特伊的畫家花園", "The Artist's Garden at Vétheuil", "莫內", "Claude Monet", "1881 年", "1881",
     "莫內一家住在塞納河邊的小村維特伊時，花園裡種滿了比人還高的向日葵。"
     "階梯兩旁擺著藍白花盆，小路上的小孩是莫內的兒子。",
     "When Monet's family lived in the village of Vétheuil on the Seine, their garden was full of sunflowers "
     "taller than a person. Blue-and-white pots line the steps, and the child on the path is one of Monet's "
     "sons."),
    ("watering_can", "nga", "46681", 1919,
     "拿澆水壺的女孩", "A Girl with a Watering Can", "雷諾瓦", "Pierre-Auguste Renoir", "1876 年", "1876",
     "小女孩穿著深藍色的天鵝絨洋裝，站在花園小路上，一手拿著小澆水壺，一手握著幾朵花。"
     "雷諾瓦用柔軟的筆觸把花和草畫得像要融進陽光裡。",
     "A little girl in a dark blue velvet dress stands on a garden path, a small watering can in one hand and a "
     "few flowers in the other. Renoir's soft brushwork lets the flowers and grass melt into the sunlight."),
    ("girl_reading", "nga", "46303", 1806,
     "讀書的少女", "Young Girl Reading", "福拉哥納爾", "Jean Honoré Fragonard", "約 1769 年", "c. 1769",
     "福拉哥納爾畫得很快，裙子的褶子只用幾筆就刷出來。美術館用科學儀器檢查時發現，"
     "這位少女原本是轉頭望向我們的，後來才被改成低頭看書。",
     "Fragonard painted fast; the folds of her dress are just a few quick strokes. When the museum examined "
     "the painting with scientific imaging, it found that the girl first turned her head toward us; she was "
     "later repainted looking down at her book."),
    ("boating_party", "nga", "46569", 1926,
     "划船", "The Boating Party", "卡薩特", "Mary Cassatt", "1893–94 年", "1893/1894",
     "卡薩特是在巴黎生活的美國畫家。1893 年夏天她在法國南部海邊畫下這幅畫，"
     "划槳的男人、抱著孩子的母親和大片的藍色海水，都畫成平平的色塊，看得出日本版畫的影響。",
     "Cassatt was an American painter who lived in Paris. She painted this one summer on the Mediterranean "
     "coast of France. The rower, the mother holding her child and the wide blue sea are laid down in flat "
     "areas of color, a sign of how much she admired Japanese prints."),
    ("breezing_up", "nga", "30228", 1910,
     "順風", "Breezing Up (A Fair Wind)", "荷馬", "Winslow Homer", "1873–76 年", "1873–1876",
     "一個男人和三個男孩駕著小帆船，在麻州格洛斯特外海迎風前進，船身被風吹得斜斜的。"
     "船尾還寫著船名「Gloucester」。",
     "A man and three boys sail a small boat off Gloucester, Massachusetts, the hull heeling over in the "
     "breeze. The boat's name, Gloucester, is painted on the stern."),
    ("white_girl", "nga", "12198", 1903,
     "白色交響曲一號", "Symphony in White, No. 1: The White Girl", "惠斯勒",
     "James McNeill Whistler", "1861–63、1872 年", "1861–63, 1872",
     "惠斯勒想像作曲一樣用顏色作畫，所以畫名叫「交響曲」。白衣、白色布簾，幾乎整幅都是白色。"
     "這幅畫被倫敦和巴黎的官方展覽拒絕，後來在巴黎的「落選者沙龍」引起轟動。",
     "Whistler wanted to paint the way a composer writes music, so he called it a symphony: a white dress, a "
     "white curtain, almost everything white. Turned down by the official exhibitions in London and Paris, it "
     "caused a sensation at the Salon des Refusés in Paris."),
    ("keelmen", "nga", "1225", 1851,
     "月光下搬運煤炭的船工", "Keelmen Heaving in Coals by Moonlight", "透納", "Joseph Mallord William Turner",
     "1835 年", "1835",
     "英國北部的泰恩河上，船工趁夜把煤炭從小船搬上大船，火把的紅光和月光照在河面上。"
     "這幅畫是和大都會那幅明亮的威尼斯配成一對的。",
     "On the river Tyne in northern England, keelmen load coal from small boats into ships at night, their "
     "torches glowing red beside the moonlight on the water. It was painted as the companion to Turner's "
     "sunny view of Venice in the Metropolitan Museum."),
    ("railway", "nga", "43624", 1873,
     "鐵路", "The Railway", "馬奈", "Edouard Manet", "1873 年", "1873",
     "鐵欄杆後面就是巴黎聖拉札車站的鐵軌，白色蒸汽剛剛冒上來。女子從書上抬頭看我們，"
     "腿上睡著一隻小狗；小女孩卻背對我們，盯著下面的火車。",
     "Behind the iron railing are the tracks of the Gare Saint-Lazare in Paris, where white steam has just "
     "risen. The woman looks up from her book at us, a puppy asleep in her lap, while the girl turns her back "
     "to watch the trains below."),
    ("monkeys", "nga", "61253", 1910,
     "熱帶森林的猴子", "Tropical Forest with Monkeys", "盧梭", "Henri Rousseau", "1910 年", "1910",
     "盧梭從來沒去過熱帶，這片叢林是他在巴黎的植物園和動物園看來的。"
     "大葉子、紅花和幾隻猴子層層疊疊，拼的時候要分清楚每一種綠色。",
     "Rousseau never went to the tropics; he built this jungle from what he saw at the botanical garden and zoo "
     "in Paris. Big leaves, red flowers and monkeys pile up in layers — you will need to tell every shade of "
     "green apart."),
    ("edward_vi", "nga", "71", 1543,
     "童年的愛德華六世", "Edward VI as a Child", "小霍爾班", "Hans Holbein the Younger", "約 1538 年",
     "probably 1538",
     "這是英王亨利八世唯一的兒子愛德華，大約一歲。霍爾班把這幅畫當作新年禮物送給國王。"
     "下面的拉丁文詩句勉勵小王子將來要超越他的父親。",
     "This is Edward, the only son of King Henry VIII of England, at about one year old. Holbein gave the "
     "painting to the king as a New Year's gift. The Latin verse below urges the little prince to surpass his "
     "father one day."),
    ("washington_stuart", "nga", "1121", 1828,
     "喬治‧華盛頓", "George Washington (Vaughan portrait)", "斯圖亞特", "Gilbert Stuart",
     "1795 年", "1795",
     "1795 年，華盛頓第一次坐在斯圖亞特面前當模特兒，這就是那次畫的。後來許多人都想要一幅，"
     "斯圖亞特便照著畫了好多複本。一美元鈔票上的華盛頓，也來自他畫的另一幅肖像。",
     "In 1795 George Washington sat for Stuart for the first time, and this is the portrait from that sitting. "
     "So many people wanted one that Stuart painted many copies. The Washington on the one-dollar bill comes "
     "from another of his portraits."),
    ("saint_marks", "nga", "32588", 1768,
     "威尼斯聖馬可廣場", "The Square of Saint Mark's, Venice", "卡納萊托", "Canaletto", "1742–44 年",
     "1742/1744",
     "十八世紀的英國貴族流行到歐洲壯遊，卡納萊托畫的威尼斯風景是他們最愛的紀念品。"
     "金色圓頂的聖馬可大教堂和粉紅色的總督府前，廣場上擠滿了人和攤販。",
     "In the 1700s young British aristocrats toured Europe, and Canaletto's views of Venice were their "
     "favorite souvenirs. In front of the golden domes of Saint Mark's Basilica and the pink Doge's Palace, "
     "the square bustles with people and market stalls."),
    ("the_mill", "nga", "1201", 1669,
     "磨坊", "The Mill", "林布蘭", "Rembrandt van Rijn", "1645–48 年", "1645/1648",
     "一座風車立在河邊的城牆上，背後是暴風雨過後的天空，夕陽把雲照亮。"
     "河邊有洗衣服的婦人、划船的人，整幅畫安靜又帶點戲劇感。",
     "A windmill stands on a bastion above the river, set against a stormy sky lit by the setting sun. Women "
     "wash clothes at the water's edge and a boatman rows by; the scene is calm yet full of drama."),
    ("lady_weyden", "nga", "51", 1464,
     "女子肖像", "Portrait of a Lady", "范德魏登", "Rogier van der Weyden", "約 1460 年", "c. 1460",
     "畫中的年輕女子是誰，已經沒有人知道。范德魏登把她頭上那層薄紗畫得幾乎透明，"
     "連別在頭飾上的小別針都看得到。她低著眼、雙手交握，顯得端莊又安靜。",
     "No one knows who this young woman was. Van der Weyden painted her veil so thin it is almost "
     "transparent; you can even see the tiny pins that hold her headdress. With lowered eyes and folded hands, "
     "she seems modest and still."),
    ("skater", "nga", "39729", 1828,
     "溜冰的人", "The Skater (Portrait of William Grant)", "斯圖亞特", "Gilbert Stuart", "1782 年", "1782",
     "傳說格蘭特先生來倫敦畫肖像那天，說今天的天氣比較適合溜冰，兩人就跑去公園溜了一圈，"
     "回來才有了這幅畫。斯圖亞特也因為這幅畫在倫敦一舉成名。",
     "The story goes that when William Grant came to sit for his portrait, he remarked that the day was better "
     "suited to skating, so painter and sitter went skating in the park first — and this picture was the "
     "result. It made Stuart famous in London."),
    ("children_beach", "nga", "52163", 1926,
     "海灘上玩耍的孩子", "Children Playing on the Beach", "卡薩特", "Mary Cassatt", "1884 年", "1884",
     "兩個小女孩坐在沙灘上，專心地玩小桶和鏟子，一點也不在意畫家在看。"
     "卡薩特很會畫孩子，從大人的高度往下看，就像在旁邊陪她們玩。",
     "Two little girls sit on the sand, busy with a pail and a spade, paying no attention to the painter. "
     "Cassatt was wonderful at painting children; we look down at them from a grown-up's height, as if we were "
     "sitting beside them."),
    ("oarsmen", "nga", "39759", 1919,
     "夏圖的划船人", "Oarsmen at Chatou", "雷諾瓦", "Pierre-Auguste Renoir", "1879 年", "1879",
     "夏圖是巴黎近郊塞納河上的小鎮，週末巴黎人都搭火車來划船。河邊幾個人正準備上一艘紅色小船，"
     "雷諾瓦用短短的筆觸畫出閃閃發亮的水面。",
     "Chatou is a town on the Seine near Paris, where Parisians came by train on weekends to go boating. A few "
     "people get ready to board a red rowboat, and Renoir's short, quick strokes make the river sparkle."),
    ("pontejos", "nga", "92", 1828,
     "蓬特霍斯侯爵夫人", "The Marquesa de Pontejos", "哥雅", "Francisco de Goya", "約 1786 年", "c. 1786",
     "侯爵夫人穿著當時最時髦的田園風洋裝，手拿一朵康乃馨，站在公園裡。"
     "這幅肖像大概是為了她的婚禮畫的，腳邊還跟著一隻巴哥犬。",
     "The marquesa wears the latest country-style fashion and holds a carnation as she stands in a park. The "
     "portrait was probably painted around the time of her wedding, and a pug trots at her feet."),
    ("rembrandt_self", "nga", "79", 1669,
     "自畫像", "Self-Portrait", "林布蘭", "Rembrandt van Rijn", "1659 年", "1659",
     "林布蘭一生畫了將近八十幅自畫像，這幅畫在他五十三歲，幾年前他才剛破產。"
     "他沒有把自己畫得年輕好看，臉上的皺紋和疲憊都老老實實地留在畫裡。",
     "Rembrandt made close to eighty self-portraits. He painted this one at fifty-three, a few years after he "
     "had gone bankrupt. He did not flatter himself: every wrinkle and every trace of weariness stays in the "
     "picture."),
]

# Fractions of the width or height cut from each side (left, top, right,
# bottom) where the museum's photo shows the frame.
CROPS = {
    "horse_fair": (0.033, 0.06, 0.033, 0.06),
    "labille_guiard": (0.105, 0.077, 0.107, 0.096),
    "joan_of_arc": (0.04, 0.04, 0.04, 0.042),
    "windmill": (0.016, 0.03, 0.022, 0.024),
}


def fetch(url, accept=None):
    headers = dict(HEADERS)
    if accept:
        headers["Accept"] = accept
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120) as response:
        return response.read()


def cached(name, url, refresh, accept=None):
    """The museum's bytes for `url`, kept in art-src so a rebuild is offline."""
    path = os.path.join(RAW, name)
    if refresh or not os.path.exists(path):
        data = fetch(url, accept)
        with open(path, "wb") as f:
            f.write(data)
    with open(path, "rb") as f:
        return f.read()


def met(pid, obj, refresh):
    record = json.loads(cached(f"{pid}.json", f"https://collectionapi.metmuseum.org/public/collection/v1/objects/{obj}",
                               refresh))
    if not record.get("isPublicDomain") or not record.get("primaryImage"):
        raise SystemExit(f"{pid}: the Met lists object {obj} as not public domain")
    return {"source": record["objectURL"], "image": record["primaryImage"], "license": "CC0",
            "accession": record.get("accessionNumber", ""), "museum_title": record["title"]}


def aic(pid, obj, refresh):
    fields = "id,title,image_id,is_public_domain,main_reference_number"
    record = json.loads(cached(f"{pid}.json", f"https://api.artic.edu/api/v1/artworks/{obj}?fields={fields}",
                               refresh))["data"]
    if not record.get("is_public_domain") or not record.get("image_id"):
        raise SystemExit(f"{pid}: the Art Institute lists artwork {obj} as not public domain")
    return {"source": f"https://www.artic.edu/artworks/{obj}",
            "image": f"https://www.artic.edu/iiif/2/{record['image_id']}/full/{AIC_WIDTH},/0/default.jpg",
            "license": "CC0", "accession": record.get("main_reference_number", ""), "museum_title": record["title"]}


def rijks(pid, obj, refresh):
    linked = "application/ld+json"
    found = json.loads(cached(f"{pid}.search.json",
                              f"https://data.rijksmuseum.nl/search/collection?objectNumber={obj}", refresh, linked))
    uri = found["orderedItems"][0]["id"]
    record = json.loads(cached(f"{pid}.json", uri, refresh, linked))
    for subject in record.get("subject_of", []):
        for carrier in subject.get("digitally_carried_by", []):
            points = [p["id"] for p in carrier.get("access_point", []) if "iiif.micr.io" in p["id"]]
            rights = [r.get("content") for r in carrier.get("referred_to_by", [])]
            if points and LICENSES["PDM"] in rights:
                base = points[0].split("/full/")[0]
                return {"source": f"https://www.rijksmuseum.nl/en/collection/{obj}",
                        "image": f"{base}/full/!{LONG_EDGE},{LONG_EDGE}/0/default.jpg",
                        "license": "PDM", "accession": obj, "museum_title": obj}
    raise SystemExit(f"{pid}: no public-domain image for Rijksmuseum {obj}")


def nga_index(refresh):
    path = os.path.join(RAW, "nga_published_images.csv")
    if refresh or not os.path.exists(path):
        with open(path, "wb") as f:
            f.write(fetch(NGA_IMAGES))
    with open(path, encoding="utf-8", newline="") as f:
        return [row for row in csv.DictReader(f) if row["viewtype"] == "primary"]


def nga(pid, obj, refresh, index):
    rows = [row for row in index if row["depictstmsobjectid"] == obj]
    if len(rows) != 1 or rows[0]["openaccess"] != "1":
        raise SystemExit(f"{pid}: NGA object {obj} has no open-access primary image")
    return {"source": f"https://www.nga.gov/collection/art-object-page.{obj}.html",
            "image": f"{rows[0]['iiifurl']}/full/!{LONG_EDGE},{LONG_EDGE}/0/default.jpg",
            "license": "CC0", "accession": obj, "museum_title": obj}


def to_srgb(image):
    """Pixels in sRGB, as the app draws them: museum masters often carry
    Adobe RGB or a camera profile."""
    icc = image.info.get("icc_profile")
    image = image.convert("RGB")
    if icc:
        source = ImageCms.ImageCmsProfile(io.BytesIO(icc))
        image = ImageCms.profileToProfile(image, source, ImageCms.createProfile("sRGB"), outputMode="RGB")
    return image


def trim_border(image):
    """Cuts away the dark, even band some museum photos keep around the
    canvas (the photographer's backdrop, a frame's shadow): from each side,
    lines whose pixels are all dark and nearly the same, up to a tenth."""
    gray = image.convert("L")
    width, height = gray.size
    pixels = gray.load()

    def plain(line):
        values = [pixels[x, y] for x, y in line]
        mean = sum(values) / len(values)
        spread = (sum((v - mean) ** 2 for v in values) / len(values)) ** 0.5
        return mean < 45 and spread < 14

    def depth(lines):
        count = 0
        for line in lines:
            if not plain(line):
                break
            count += 1
        return count

    step = max(1, min(width, height) // 400)
    xs, ys = range(0, width, step), range(0, height, step)
    left = depth([[(x, y) for y in ys] for x in range(width // 10)])
    right = depth([[(width - 1 - x, y) for y in ys] for x in range(width // 10)])
    top = depth([[(x, y) for x in xs] for y in range(height // 10)])
    bottom = depth([[(x, height - 1 - y) for x in xs] for y in range(height // 10)])
    if left or right or top or bottom:
        # A pixel more, so the band's soft edge goes too.
        image = image.crop((left + (left > 0), top + (top > 0), width - right - (right > 0),
                            height - bottom - (bottom > 0)))
    return image


def save_jpeg(image, path, target):
    """The highest quality that fits `target` bytes, from 90 down."""
    for quality in range(90, 49, -4):
        buffer = io.BytesIO()
        image.save(buffer, "JPEG", quality=quality, optimize=True, subsampling=2)
        if buffer.tell() <= target:
            break
    with open(path, "wb") as f:
        f.write(buffer.getvalue())
    return quality


def ssimulacra2(reference, candidate):
    out = subprocess.run(["ssimulacra2", reference, candidate], capture_output=True, text=True, check=True)
    return float(out.stdout.split()[-1])


def save_avif(image, path):
    """The smallest AVIF that scores as well as the JPEG `save_jpeg` makes in
    TARGET_BYTES, but no higher than AVIF_CEILING."""
    with tempfile.TemporaryDirectory() as tmp:
        master = os.path.join(tmp, "master.png")
        image.save(master)
        jpeg = os.path.join(tmp, "jpeg.jpg")
        save_jpeg(image, jpeg, TARGET_BYTES)
        target = min(AVIF_CEILING, ssimulacra2(master, jpeg))
        best, low, high = None, 30, 95
        while low <= high:
            quality = (low + high) // 2
            avif = os.path.join(tmp, f"{quality}.avif")
            decoded = os.path.join(tmp, f"{quality}.png")
            subprocess.run(["avifenc", "-j", "1", "-s", "6", "-q", str(quality), master, avif],
                           capture_output=True, check=True)
            subprocess.run(["avifdec", avif, decoded], capture_output=True, check=True)
            score = ssimulacra2(master, decoded)
            if score >= target:
                best, high = (quality, avif, score), quality - 1
            else:
                low = quality + 1
        if best is None:
            raise SystemExit(f"{path}: no AVIF quality reaches {target:.1f}")
        quality, avif, score = best
        with open(avif, "rb") as src, open(path, "wb") as dst:
            dst.write(src.read())
    return quality, score, target


def build(refresh):
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    index = nga_index(refresh) if any(p[1] == "nga" for p in PAINTINGS) else []
    manifest = []
    encodes = []
    pool = ThreadPoolExecutor(os.cpu_count())
    for (pid, museum, obj, died, title_zh, title_en, artist_zh, artist_en, year_zh, year_en,
         about_zh, about_en) in PAINTINGS:
        if died > LAST_DEATH_YEAR:
            raise SystemExit(f"{pid}: {artist_en} died in {died}, still in copyright somewhere")
        info = {"met": met, "aic": aic, "rijks": rijks}[museum](pid, obj, refresh) if museum != "nga" \
            else nga(pid, obj, refresh, index)
        raw = cached(f"{pid}.jpg", info["image"], refresh)
        image = trim_border(to_srgb(Image.open(io.BytesIO(raw))))
        if pid in CROPS:
            left, top, right, bottom = CROPS[pid]
            w, h = image.size
            image = image.crop((round(w * left), round(h * top), round(w * (1 - right)), round(h * (1 - bottom))))
        image.thumbnail((LONG_EDGE, LONG_EDGE), Image.LANCZOS)
        encodes.append((pid, image.size, info["museum_title"],
                        pool.submit(save_avif, image.copy(), os.path.join(OUT, f"gallery_{pid}.avif"))))
        thumb = image.copy()
        thumb.thumbnail((THUMB_EDGE, THUMB_EDGE), Image.LANCZOS)
        save_jpeg(thumb, os.path.join(OUT, f"gallery_{pid}_thumb.jpg"), 40_000)
        manifest.append({
            "id": pid,
            "title": {"zh": title_zh, "en": title_en},
            "artist": {"zh": artist_zh, "en": artist_en},
            "artistDied": died,
            "year": {"zh": year_zh, "en": year_en},
            "museum": {"zh": MUSEUMS[museum]["zh"], "en": MUSEUMS[museum]["en"]},
            "accession": info["accession"],
            "source": info["source"],
            "imageURL": info["image"],
            "license": info["license"],
            "licenseURL": LICENSES[info["license"]],
            "about": {"zh": about_zh, "en": about_en},
            "width": image.width,
            "height": image.height,
        })
    for pid, (width, height), museum_title, encode in encodes:
        quality, score, target = encode.result()
        size = os.path.getsize(os.path.join(OUT, f"gallery_{pid}.avif"))
        print(f"  {pid}: {width}x{height} q{quality} {score:.1f}/{target:.1f} {size // 1024} KB  ({museum_title})")
    pool.shutdown()
    with open(os.path.join(OUT, "gallery_manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"  gallery_manifest.json: {len(manifest)} paintings")


if __name__ == "__main__":
    build("--refresh" in sys.argv[1:])
