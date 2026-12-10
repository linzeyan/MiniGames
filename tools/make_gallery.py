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
fetches them again. Out: SmallGame/Resources/Gallery/ — `gallery_<id>.jpg`
(long edge 2048 px, about 600 KB), `gallery_<id>_thumb.jpg` (the wall) and
`gallery_manifest.json`.

    python3 -I tools/make_gallery.py [--refresh]
"""
import csv
import io
import json
import os
import sys
import urllib.request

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
    ("card_players", "met", "435868", 1906,
     "玩紙牌的人", "The Card Players", "塞尚", "Paul Cézanne", "1890–92 年", "1890–92",
     "塞尚在故鄉艾克斯找當地的農人當模特兒，前後畫了五幅玩紙牌的人。"
     "他們專心看著手上的牌，沒有人說話，畫面安靜又穩重。",
     "Cézanne used farmhands from around his hometown of Aix-en-Provence as models and painted five versions "
     "of the card players. The men study their cards in silence, and the whole scene feels calm and solid."),
    ("dance_class", "met", "438817", 1917,
     "舞蹈課", "The Dance Class", "竇加", "Edgar Degas", "1874 年", "1874",
     "竇加最愛畫芭蕾舞者，不是在舞台上，而是在排練和休息的時候。拄著手杖的老師是有名的舞蹈大師佩羅。"
     "仔細看，有的女孩在抓背、有的在整理裙子。",
     "Degas loved to paint ballet dancers — not on stage, but rehearsing and resting. The teacher leaning on "
     "his stick is the famous ballet master Jules Perrot. Look closely: one girl scratches her back, another "
     "fixes her skirt."),
    ("ia_orana_maria", "met", "438821", 1903,
     "聖母頌", "Ia Orana Maria (Hail Mary)", "高更", "Paul Gauguin", "1891 年", "1891",
     "這是高更搬到大溪地之後畫的第一幅大作品。他把聖母和聖嬰畫成穿著花布的大溪地母子，"
     "畫名是大溪地話的「萬福瑪利亞」。左邊花叢後面還藏著一位黃翅膀的天使。",
     "Gauguin's first major painting after he moved to Tahiti. He shows Mary and the infant Jesus as a "
     "Tahitian mother and child in a flowered cloth; the title is Tahitian for \"Hail Mary\". An angel with "
     "yellow wings hides behind the flowers on the left."),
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
    ("childs_bath", "aic", "111442", 1926,
     "孩子的沐浴", "The Child's Bath", "卡薩特", "Mary Cassatt", "1893 年", "1893",
     "卡薩特是住在巴黎的美國畫家，也是少數和印象派一起展出的女性。她最常畫母親和孩子。"
     "從上往下看的角度和大片的條紋布，是向日本浮世繪學的。",
     "Cassatt was an American painter living in Paris and one of the few women who showed with the "
     "Impressionists. Mothers and children were her favorite subject. The view from above and the bold "
     "striped dress are lessons she took from Japanese prints."),
    ("moulin_rouge", "aic", "61128", 1901,
     "紅磨坊", "At the Moulin Rouge", "羅特列克", "Henri de Toulouse-Lautrec", "1892–95 年", "1892–95",
     "紅磨坊是巴黎有名的歌舞廳，羅特列克天天在那裡畫畫。後方那個戴帽子的矮個子就是他自己，"
     "旁邊高高的是他的表哥。右邊被燈光照成綠色的臉，讓夜晚顯得有點詭異。",
     "The Moulin Rouge was a famous Paris dance hall, and Toulouse-Lautrec drew there almost every night. The "
     "short man in a hat at the back is the artist himself, beside his tall cousin. The face lit green on the "
     "right gives the night an eerie edge."),
    ("vangogh_self", "aic", "80607", 1890,
     "自畫像", "Self-Portrait", "梵谷", "Vincent van Gogh", "1887 年", "1887",
     "梵谷沒錢請模特兒，就對著鏡子畫自己，一生畫了三十多幅自畫像。這幅是在巴黎畫的，"
     "他學了秀拉的點描，用一個個短小的色點排出臉和背景。",
     "Van Gogh couldn't afford models, so he painted himself in the mirror — more than thirty self-portraits "
     "in all. This one was painted in Paris, where he borrowed Seurat's dots and built the face and background "
     "from short dabs of color."),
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
    ("watson_shark", "nga", "46471", 1815,
     "華生與鯊魚", "Watson and the Shark", "科普利", "John Singleton Copley", "1778 年", "1778",
     "1749 年，十四歲的華生在古巴哈瓦那港游泳時被鯊魚攻擊，失去了一條腿。船上的人拚命拉他上船，"
     "他後來活了下來，還當上倫敦市長，請科普利把這一刻畫成畫。",
     "In 1749, fourteen-year-old Brook Watson was attacked by a shark while swimming in Havana harbor and lost "
     "a leg. The sailors fight to pull him out; he survived, later became Lord Mayor of London, and asked "
     "Copley to paint the moment."),
]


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


def build(refresh):
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    index = nga_index(refresh) if any(p[1] == "nga" for p in PAINTINGS) else []
    manifest = []
    for (pid, museum, obj, died, title_zh, title_en, artist_zh, artist_en, year_zh, year_en,
         about_zh, about_en) in PAINTINGS:
        if died > LAST_DEATH_YEAR:
            raise SystemExit(f"{pid}: {artist_en} died in {died}, still in copyright somewhere")
        info = {"met": met, "aic": aic, "rijks": rijks}[museum](pid, obj, refresh) if museum != "nga" \
            else nga(pid, obj, refresh, index)
        raw = cached(f"{pid}.jpg", info["image"], refresh)
        image = trim_border(to_srgb(Image.open(io.BytesIO(raw))))
        image.thumbnail((LONG_EDGE, LONG_EDGE), Image.LANCZOS)
        quality = save_jpeg(image, os.path.join(OUT, f"gallery_{pid}.jpg"), TARGET_BYTES)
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
        size = os.path.getsize(os.path.join(OUT, f"gallery_{pid}.jpg"))
        print(f"  {pid}: {image.width}x{image.height} q{quality} {size // 1024} KB  ({info['museum_title']})")
    with open(os.path.join(OUT, "gallery_manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"  gallery_manifest.json: {len(manifest)} paintings")


if __name__ == "__main__":
    build("--refresh" in sys.argv[1:])
