#!/usr/bin/env python3
"""Sync the canonical literary script into Godot dialogue data and a full transcript.

English translations are reviewed separately (merge_yoz_en.py). Re-running --sync
preserves every existing `en` line and `title_en` by scene id + speaker + source
text, so adding a line cannot silently attach a translation to the wrong dialogue.
New or rewritten lines stay untranslated until reviewed or explicitly overridden.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "docs/zh/Z年纪事_全量文学剧本_去AI重排整合版.md"
GODOT = ROOT / "godot_project"
DATA_OUT = GODOT / "data/story_dialogue.json"
TRANSCRIPT_OUT = ROOT / "铁冬_全量对话剧本_Gemini.md"
ALLOWED_MOODS = {"calm", "sad", "intense"}
PORTRAIT_ROLES = {
    "aleksei", "chernov", "fyodor", "ivan", "anna", "pasha", "gulya", "lana",
    "pavel", "ash", "leonov", "yelena", "zakhar", "osk",
    "katya", "lyudmila", "vikina", "dispatcher", "sergei", "accountant",
    "vasily", "zhukov", "medicine_seller", "boyko", "jana",
}

# Curated translations for lines rewritten in the canonical Chinese script.
# Keyed by scene id and exact Chinese text so line insertions cannot shift them.
ENGLISH_OVERRIDES = {
    ("3-2", "这里是诺沃斯克最后的地下黑市。废弃机车库的铁轨间挤着帆布棚、补锅摊和换药的柜台；炉火把棚顶熏黑，几处灯还亮着，摊主敲打零件的声音一直没停。清杀队的巡逻车只在外围绕行——棚户巷窄，废车和岔道多，灯一照进去，反倒成了私兵的靶场。几名拿旧步枪和道钉枪的守卫看住出入口，狂暴者闯近时，他们就鸣枪把人赶回铁轨另一侧。"):
        "This is the last underground market in Novorsk. Canvas stalls, repair benches, and medicine counters crowd the tracks between abandoned locomotives. Stove smoke blackens the roofs; a few lamps still burn, and stallholders keep hammering at parts. OSK patrol trucks circle the perimeter but do not enter the narrow lanes and branching rows of derelict cars. Armed guards with old rifles and rail spikes watch the entrances, driving Rabid back across the tracks when they come near.",
    ("3-2", "这里谈不上富足，但比配给站更像一个还在运转的地方：有人修鞋、有人磨刀，也有人拿半袋煤换一把抗生素。被户籍簿和配给表一笔划掉的人，都挤在这片黑区里，靠交换、修补和彼此守夜撑下去。"):
        "There is no real abundance here, but the place feels more alive than the ration office: someone repairs boots, someone sharpens knives, someone trades half a sack of coal for antibiotics. People crossed out of the census and ration ledgers crowd into this black zone, surviving by barter, repairs, and keeping watch for one another.",
    ("3-2", "几个药贩子围在一台老式矿石收音机旁。短波 6.66 MHz 上反复传出黑市商贩的买卖暗号：【六六六……土豆换鳞粉……烙铁保平安……】。那是摊主招揽生意的呼号，不是求救信号。"):
        "A few medicine sellers crowd around an old crystal radio. On shortwave 6.66 MHz, the black-market traders repeat their barter code: [Six-six-six... potatoes for scale-powder... the branding iron keeps you safe...]. It is a call for business, not a distress signal.",
    ("3-2", "几个药贩子围在一台老式矿石收音机旁。短波 6.66 MHz 上反复传出黑市商贩的买卖暗号：【六六六……土豆换鳞粉……烙铁保平安……】那是摊主招揽生意的呼号，不是求救信号。"):
        "A few medicine sellers crowd around an old crystal radio. On shortwave 6.66 MHz, the black-market traders repeat their barter code: [Six-six-six... potatoes for scale-powder... the branding iron keeps you safe...]. It is a call for business, not a distress signal.",
    ("3-2", "喊什么喊！烫成三级烧伤，清杀队的刮片枪就测不出反应！这就叫‘工业事故’，懂不懂？不然明早直接拉上铁壳号！"):
        "What are you yelling about? Burned that badly, their scraper won't register anything. That's an ‘industrial accident,’ understand? Otherwise, they'll put you straight on the Buran in the morning!",
    ("3-2", "小子，内务部特勤连押的是一百七十六个退了烧的人。疗养所是写给家属看的。暴雪封了山线，车暂时还压在西站加煤，真要开进鹰嘴崖 3 号废矿。列车一进矿区，他们就封死洞口，把人和账一道抹掉。发车时刻我不知道，只有西站调度室那道盖红章的令上有。"):
        "Kid, the OSK special unit is escorting a hundred and seventy-six people whose fevers have broken. The sanatorium is what they tell the families. Blizzards blocked the mountain line so the train is still coaling at West Station, but it's headed for abandoned Pit No. 3 at Eagle's Crag. Once inside, they seal the tunnel and erase the people with the ledger. I don't know the departure time; only the red-stamped order in the West Station dispatch room has it.",
    ("3-2", "我在这条山线上开了二十五年。西站有张检修图，抄出来。车真停在鹰嘴崖，你得先知道从哪儿下到谷底。还有，市场东边那间旧信号检修室，我在 4.17 MHz 上听到过几秒短波回声。清杀队的监听组正在找这段频率，发报的人应该还在附近。"):
        "I've driven this mountain line for twenty-five years. I copied a maintenance map from West Station. If the train stops at Eagle's Crag, you need to know how to get down to the valley. There's something else: I heard a few seconds of shortwave echo at 4.17 MHz from the old signal workshop east of the market. The OSK listening unit is tracking that frequency. Whoever sent it should still be nearby.",
    ("3-2A", "市场地图东侧棚户巷标着一间旧铁路信号检修室。阿列克谢推开门时，收音机的 6.66 MHz 买卖暗号已经听不见了；桌上的短波机却刚从 4.17 MHz 切回静音。电池、手摇发电柄和压在旋钮下的庄园平面图说明，这个固定发射点已用了很久。内务部的监听组也在追这段频率，附近每多响几秒，搜查圈就会收紧一圈。"):
        "The market map marks an old railway signal workshop in the eastern shanty lane. When Aleksei opens the door, the traders' 6.66 MHz code is gone; the shortwave set on the table has just gone silent from 4.17 MHz. Batteries, a hand crank, and a manor plan pressed under the dial show that this fixed transmission point has been in use for a long time. OSK's listening unit is tracking the frequency; every few seconds on air tightens the search around it.",
    ("3-2A", "门后的女人没有举枪。她先关掉发射机，再把监听耳机摘下来。她是茹科夫专员的女儿叶莲娜，也是这条秘密广播的架设者。她用低功率的 4.17 MHz 短波，断续向城外的医疗救援频道通报退烧者仍然活着；内务部正沿着这段频率测向搜查。她把发射点固定在这间旧信号检修室，也保留了一条从排污检修管进入松林庄园的路线。"):
        "The woman behind the door does not raise a gun. She switches off the transmitter and removes her headphones. She is Yelena, Commissioner Zhukov's daughter, and the one who built the secret broadcast. In brief, low-power bursts on 4.17 MHz, she tells a medical rescue channel outside the city that those whose fevers broke are still alive. OSK is triangulating the frequency. She keeps the transmitter in this fixed workshop and has preserved a route into Pine Manor through the drainage duct.",
    ("3-2A", "你知道他们已经在追这段频率了吗？"):
        "You know they're already tracking this frequency?",
    ("3-2A", "我播了很多次。终于有人回话，我却先把发射机关了。我父亲把账本、第三节的记录，还有成库房压着不发的进口药和吃食都锁在庄园里。排污管格栅松了，我带你进去。"):
        "I've sent the message many times. When someone finally answered, I shut the transmitter off first. My father has the ledgers, Boxcar Three's records, and whole storerooms of unissued imported medicine and food locked in the manor. The drainage grate is loose. I'll take you in.",
    ("3-2A", "知道。天线我已经收了。先把门打开，出去以后再算。"):
        "I know. I've folded the antenna away. Open the door first. We'll count the cost after we get out.",
    ("3-3", "别替我算这笔账。门是我开的，水是我递的，4.17 MHz 的短波也是我架的。你说划掉的名字就是死人。好，写叶莲娜。盖你的红章，叫他们把我也装进第三节。"):
        "Don't balance this for me. I opened the door, I brought the water, and I set up the 4.17 MHz transmitter. You said a crossed-out name was a dead person. Fine. Write Yelena. Stamp it red and have them put me in Boxcar Three.",
    ("3-3", "刚才那车透析液推进炉子时，你闻见了吗？外头有人为半勺麦糊告密。你把救命的药烧了，让我在这二十六度的屋里喝茶。"):
        "Did you smell the dialysis fluid when they pushed that cart into the furnace? Outside, people inform on one another for half a spoonful of mash. You burned life-saving medicine so I could drink tea in this room at twenty-six degrees.",
    ("1-4A", "阿列克谢踩响一块冻裂的冰壳。扎哈尔猛地抬头，正往棉袄里塞的滤芯掉在雪上。远处巡逻灯扫过来；他看了阿列克谢一眼，脸上的血色退了个干净。"):
        "Aleksei's boot crunches on a patch of frozen ice. Zakhar jerks his head up; the filter cartridge he was slipping into his coat falls into the snow. A patrol light sweeps across the yard. He looks at Aleksei, and the color drains from his face.",
    ("1-4A", "别喊巡逻队。我叫扎哈尔。以前我替配给站登记每一袋粮，后来那本账上只剩空格。你不把这只滤芯的事报上去，我就跟你走，替你认废料、找补给。别把这当忠诚——我只是不想再挨饿。"):
        "Don't call the patrol. My name is Zakhar. I used to record every sack at the ration office; now that ledger holds nothing but blanks. If you don't report this filter, I'll come with you and help identify salvage and find supplies. Don't mistake it for loyalty. I just don't want to go hungry again.",
    ("1-4A", "阿列克谢问他，如果清杀队愿意拿配额换一份举报，他会怎么做。扎哈尔没有否认，只用拇指擦掉账本封面上的冻泥。"):
        "Aleksei asked what Zakhar would do if the OSK offered him a ration quota in exchange for a denunciation. Zakhar did not deny it; he only wiped the frozen mud from the ledger's cover with his thumb.",
    ("1-4A", "要是他们给的配额比你给的多，我会把知道的都报上去。账不会替谁讲情。"):
        "If they offer me a larger quota than you do, I'll report everything I know. A ledger pleads for no one.",
    ("2-3", "他叫瓦西里·费奥多罗维奇。把名字、年纪和工种都记上：二十岁，机务段的三级司炉工。等全城的门砸开那天，你当着大伙的面，把他的名字念出来。"):
        "His name was Vasily Fyodorovich. Write down his name, age, and trade: twenty years old, a third-grade stoker in the locomotive depot. When the doors across the city finally come down, read his name aloud in front of everyone.",
    ("2-4", "第三十七例！阿廖沙，这是第三十七例完整记录！只要给他们水，熬过第四天的高热和抽搐，灰鳞就会开始剥落！这不是绝症，他们能自己挺过来！"):
        "Case thirty-seven! Alyosha, the thirty-seventh complete record! Keep them hydrated and get them through the fever and convulsions on the fourth day; the Grey Scale starts to slough off! This isn't terminal. They can pull through on their own.",
    ("2-4", "在靠墙的一张铁床上，用医用牛皮带死死绑着一个年轻女孩。她在高烧中昏睡了三天，几乎没有醒来，手腕被皮带磨得皮开肉绽。但此刻，她身上的高热正在消退，原本硬化如蛇皮的灰白角质正大片大片地从胸口和颈部剥落，露出底下粉红色的新生皮肤。她的呼吸虚弱而均匀。"):
        "On an iron bed against the wall, a young girl is strapped down with medical leather belts. She has spent three days lost in a fevered sleep, barely waking; the straps have rubbed her wrists raw. But now her fever is breaking. Grey-white keratin, hardened like snakeskin, is sloughing from her chest and neck in great sheets, revealing pink new skin beneath. Her breathing is faint but even.",
    ("2-4", "铁床上的女孩突然发出一声微弱的呻吟。阿列克谢猛地转过头。"):
        "The girl on the iron bed lets out a faint moan. Aleksei turns sharply toward her.",
    ("2-4", "她艰难地睁开眼睛，瞳孔清澈透明。她看了看阿列克谢胸前的铁路调度工牌，又看向他大衣口袋里露出的妹妹照片，干裂的嘴唇吃力地开合："):
        "She opens her eyes with difficulty, her pupils clear. She looks at the railway dispatcher's badge on Aleksei's chest, then at the photograph of his sister peeking from his coat pocket. Her cracked lips move with effort:",
    ("2-4", "是我妹妹。你怎么会在疗养院？"):
        "She's my sister. How did you get to the sanatorium?",
    ("2-4", "我是安娜，档案号 0419。昨夜留观站暖气管冻裂提前清仓，清杀队把我们押去西站编组场装上待发闷罐。我在站台上烧到休克，被当成死人丢在雪里。梁医生和古丽娅发现我还有气，把我带回疗养院。高烧时我怕伤人，才用皮带把自己绑在床栏上。"):
        "I'm Anna, file 0419. Last night a heating pipe burst at the observation ward and they cleared everyone out early, marching us to West Yard to load the waiting boxcar. I went into shock from the fever on the platform and they left me in the snow for dead. Dr. Leonov and Gulya found I was still breathing and brought me back. I strapped myself to the rail because I was afraid of hurting someone in the fever.",
    ("2-4", "那你最后一次见拉娜时，她还醒着吗？"):
        "When you last saw Lana, was she still awake?",
    ("2-4", "昨晚装车前，我短暂醒过一次。拉娜让我再看一眼体温计：三十六度八。她手背的鳞都掉了，还隔着铁网把半片阿司匹林塞给我。她让我记住你在货运站，说你会来接她。"):
        "Before they loaded her last night, I woke briefly. Lana asked me to check the thermometer once more: thirty-six point eight. The scales had fallen from the back of her hand. She slipped me half an aspirin through the wire. She told me to remember you worked at the freight yard and said you would come for her.",
    ("1-1", "阿列克谢的手停了一下，毛巾上的温水滴在铁盆里，溅出轻微的脆响。他从大衣内袋摸出那张皱巴巴的假便条——那是他前天夜里模仿妹妹字迹写的：“医院派去外地支援两周，电报不通，按时用药，勿念。拉娜。”"):
        "Aleksei's hand faltered; warm water dripped from the cloth into the iron basin with a faint, brittle sound. From his inner coat pocket he drew the crumpled forged note — he had copied his sister's hand two nights before: “Sent out of town by the hospital on a two-week medical detail. Telegraph lines are down. Take your medicine on time. Don't worry. — Lana.”",
    ("1-1", "阿廖沙……你手背上的蓝印子，洗不掉吧？……隔壁维京娜说，手上盖了这个章的人，夜里走路都不能挺胸……"):
        "Alyosha... that blue mark on your hand, it won't wash off, will it? ...Vikina next door says a person stamped like that can't walk at night with his chest held up...",
    ("1-1", "整栋楼的管道里，原本微弱的蒸汽哨声噗地断了。为了在系统里换取“全楼保暖评级达标”，核算站强行把所有未送达的配额勾选为“已签收”。"):
        "In the pipes throughout the building the faint steam whistle gave a puff and stopped. To earn the system's “whole-building heating rating: compliant,” the accounting office had ticked every undelivered quota as “signed for.”",
    ("1-2", "在南库 3 号水泥柱后面，一个穿着破烂黑棉袄的男人正跪在冰水沟旁，怀里紧紧裹着旧军毯里的小孩。孩子一只僵白的小手露在毯子外，嘴唇冻得发紫，胸口没有起伏。男人把那只手按在自己胸口，想把身上剩下的热气分给她。"):
        "Behind concrete column 3 in the south hall, a man in a ragged black padded coat knelt beside a gutter of ice water, holding a child tightly wrapped in an old army blanket. One stiff, pale little hand protruded from the blanket, her lips were blue-purple with cold, and her chest did not rise. The man pressed that hand against his own chest, trying to share whatever warmth remained in him.",
    ("1-2", "档案 0892，谢尔盖。昨日 22:00 已移交乌拉尔山线站。主脑记录：已出清。当前坐标在册人数：0。"):
        "File 0892, Sergey. Transferred to the Ural Line Station yesterday at 22:00. Central record: cleared. Persons registered at this coordinate: zero.",
    ("1-2", "长官，机器搞错了。我昨天还在锅炉房换班……玛丽亚昨夜就没了。给我块布，让我把她裹好。我不能把她一个人留在这儿。"):
        "Officer, the machine's wrong. I was covering a shift at the boiler house yesterday... Maria died last night. Give me a piece of cloth to wrap her in. I can't leave her here alone.",
    ("1-2", "长官，求你……至少给我块布。我得把她带走。"):
        "Officer, please... at least give me a piece of cloth. I have to take her with me.",
    ("1-3", "阿列克谢用撬棍顶开 602 楼下一楼锅炉房的生锈通风铁窗，冰冷的夜风瞬间灌满了他的领口。若灰烬同行，它会率先钻出狭窄的窗缝，落入两米深的积雪中，警惕地伏在雪坑里。"):
        "Aleksei used the crowbar to force the rusted ventilation window of the boiler room on the ground floor below Block 602; the freezing night wind poured straight into his collar. If Ash was with him, the dog slipped through the narrow gap first, dropping into two metres of snow and flattening warily into a hollow.",
    ("1-3", "女人惊恐地抬起手遮挡强光，嘴里还在徒劳地辩解：“我好了……真的好了，我不咬人……”"):
        "The woman flung up a hand against the light, still protesting in vain: “I'm better... really better, I don't bite...”",
    ("1-3", "阿列克谢退进煤堆的阴影里，手按住颤抖的膝盖。灰烬若同行，就伏在他靴边，一声未吭。"):
        "Aleksei backed into the shadow of the coal pile and pressed a hand to his shaking knee. If Ash was with him, the dog lay by his boot without a sound.",
    ("1-3", "告示上说，高热后的感染者只会恶化，最后失去神志。可她还认得儿子，烧也退了，手背的鳞正一片片脱落。"):
        "The notice said the infected only worsened after a high fever, until they lost their minds. Yet she still knew her son; her fever had broken, and the scales were flaking from the back of her hand.",
    ("1-3", "阿列克谢怔在煤堆边：并不是人人都能熬过来，可眼前这个女人正在好转。"):
        "Aleksei stared from the coal pile: not everyone made it through, yet this woman was getting better.",
    ("1-3", "阿列克谢摸到口袋里那张红码回执。也许拉娜的烧也能退。"):
        "Aleksei felt the red-code receipt in his pocket. Maybe Lana's fever could break too.",
    ("1-4A", "阿列克谢问他，如果清杀队愿意拿配额换一份举报，他会怎么做。扎哈尔没有否认，只用拇指擦掉账本封面上的冻泥。"):
        "Aleksei asks what Zakhar would do if the OSK offered him a ration quota in exchange for a denunciation. Zakhar does not deny it; he only wipes the frozen mud from the ledger's cover with his thumb.",
    ("3-2", "在车厢暗处，一个假药贩正将一根烧得通红的火烙铁按在一个工人的手背上。焦糊的人肉臭味伴随着惨叫声散开，工人原本轻微起鳞的手背被硬生生烫成一片焦黑的烂肉。"):
        "In the dark of a boxcar, a fake-medicine peddler presses a red-hot branding iron against a worker's hand. The reek of scorched flesh spreads with the man's screams; the back of his hand, where the scales had only just begun to show, is seared into a charred mass of raw meat.",
    ("3-2", "机车驾驶室里，老轨伊万正坐在悬空的铁座上，就着一听发绿的腌酸黄瓜喝着烈性工业酒精。"):
        "In the locomotive cab, Old Ivan sits on a hanging iron seat, drinking potent industrial alcohol and chasing it with a tin of green pickles.",
    ("3-3", "> 叶莲娜同行时　她把通行证按在审计总账上。铜徽碰到杯托，茶水漫过杯沿。"):
        "With Yelena present, she pressed the pass onto the ledger. The brass badge tapped the saucer and tea spilled over the rim.",
    ("3-3", "笔尖悬在空白的一行上。墨洇开了，茹科夫的手往铃边挪了一寸，又停下。"):
        "The nib hung above the empty line. Ink spread into the paper. Zhukov's hand moved an inch toward the bell, then stopped.",
    ("4-1", "阿列克谢走进粉尘，面罩内侧全是自己粗重的呼吸声。若灰烬同行，它走到第一道岩缝前便夹紧尾巴，低低呜咽。"):
        "Aleksei stepped into the dust, his breathing loud inside the mask. If Ash was with him, the dog tucked its tail and whined at the first crack in the rock.",
    ("4-1", "断面如同被切开的千层糕：上面是黑色的煤系地层，中间是冻结了数万年的淡蓝永冻冰层，而在永冻层最深处，一道宽达数米的暗红色脉络被炸得粉碎，灰白色的丝状物从岩缝中渗出。"):
        "The exposed rock looked like a slice through a layer cake: black coal-bearing strata above, pale blue ice frozen for tens of thousands of years below. Deepest of all, a dark red seam several metres wide had been blown apart, with grey-white threads seeping from the cracks.",
    ("4-1", "贯通作业面的岩壁旁，一只矿测员的铁皮工具箱被冲击波掀翻了。里面的便携磁带记录器摔裂了外壳，磁带停在最后几分钟。它原本用来口述记录地层和爆破进度。"):
        "By the breakthrough face, the blast had overturned a mine surveyor's tin toolbox. The casing of the portable tape recorder inside was cracked, the tape stopped in its final minutes. They had used it to dictate notes on the strata and blasting progress.",
    ("4-1", "阿列克谢按下回放键。钻机声沉闷地震着，碎石滚过铁轨。接着，一个男人在咳嗽间喊："):
        "Aleksei pressed play. A drill throbbed, muffled, and loose rock rattled across the rails. Then a man shouted between coughs:",
    ("5-1", "阿列克谢把佳娜护在胸前，另一只手拔下墙边的消防斧，劈开堵在楼梯上的燃烧木板，冲向底楼。"):
        "Aleksei held Jana tight against his chest, yanked the fire axe off the wall with his free hand, and chopped through the burning boards across the stairs before running for the ground floor.",
    ("5-1", "火星四溅，最后一块焊点在铁锤的猛击下断裂。上百名满脸黑灰的居民终于撞开铁门，像潮水一样跌滚进室外的暴风雪中。若灰烬同行，它会在雪地里迎上去，咬住佳娜的棉袄后摆，把女孩带到避风处；随后住户们伸手接过孩子，护进人群。"):
        "Sparks flew; the last weld gave way under a hammer blow. More than a hundred soot-faced residents finally broke the iron door and poured out into the blizzard like a flood, stumbling and rolling into the snow. If Ash was with him, the dog bounded forward, caught the hem of Jana's padded coat, and led her out of the wind before the residents took the child into the shelter of the crowd.",
    ("5-1", "没人欢呼。有人把伤者扶到背风处，有人一遍遍叫邻居的名字，确认没人留在楼里。其余人抬头看着赫鲁晓夫楼烧起来。那是他们住了多年的地方；火沿楼道一层层往上爬，熟悉的窗子先亮，接着黑下去。一个女人认出了自家的窗，往前走了半步，又停住。阿列克谢手里攥着那张熏黑的领粮券，纸边被汗和雪揉成了灰。没人说话，只有孩子的咳嗽和玻璃在火里炸裂的声音。"):
        "Nobody cheered. Some carried the injured out of the wind; others called their neighbours' names over and over to make sure no one remained inside. The rest looked up at the apartment block where they had lived for years. Fire climbed the stairwell; familiar windows flared bright, then went dark. A woman recognized her own window and took half a step toward it before stopping. Aleksei still clutched the scorched ration slip, its edges rubbed to ash by sweat and snow. Nobody spoke; only a child coughed as glass burst in the fire.",
    ("5-1", "有人从门房抱出一台旧电台，旋钮刚转过内务部频段，喇叭里便炸出一串急促的呼叫：布拉风号在鹰嘴崖脱轨，押运目标未清点。附近肃清小队立即集合，封锁检修线；发现幸存者，就地清除。"):
        "Someone brought an old radio out of the gatehouse. As the dial crossed the Interior Ministry band, the speaker burst into urgent calls: the Buran had derailed at Eagle's Crag, the prisoners were unaccounted for, and all nearby OSK units were to assemble, seal the service line, and eliminate any survivors on sight.",
    ("5-1", "阿列克谢把莫辛纳甘的背带收紧，检查了一遍枪机。伤员被安置在门房，愿意跟去的人从废墟边捡起手电和铁管。等最后一个孩子被交到邻居怀里，他们才沿着铁路灯影朝鹰嘴崖出发。"):
        "Aleksei tightened the Mosin's sling and checked the bolt. They settled the injured in the gatehouse while those willing to go picked up flashlights and iron pipes from the rubble. Only when the last child was placed in a neighbour's arms did they set out for Eagle's Crag along the lights of the railway.",
    ("5-2", "莫辛纳甘斜背在肩后，阿列克谢滑下雪坡，踩着齐膝深的积雪走向侧翻的第三节闷罐车厢。"):
        "With the Mosin slung across his back, Aleksei slid down the slope and waded through knee-deep snow toward the overturned third boxcar.",
    ("5-2", "车厢铁门被撞得严重扭曲变形。阿列克谢没有放下肩上的莫辛纳甘。他招呼几名还站得住的人，在翻倒的转向架旁找到一截折断的制动拉杆，楔进门缝。众人一齐压下去，锈死的门闩终于崩开。"):
        "The impact had twisted the iron door. Aleksei kept the Mosin on his shoulder and called over the few people still on their feet. Beside the overturned bogie they found a broken brake rod, wedged it into the gap, and leaned on it together until the rusted latch gave.",
    ("5-2", "门开的前一刻，他对着铁皮里面喊了两声：“拉娜！”"):
        "Just before the door opened, he called through the steel twice: “Lana!”",
    ("5-2", "透明工业清漆底下，压着一张发脆的复写纸调拨单，上面是他再熟悉不过的签名：\n【004 号车皮入编调拨单 · 转运单位：内务部疫区人员转运计划 · 调拨签发：货运中心三级调度员 阿·莫罗佐夫】"):
        "Under the clear industrial varnish lay a brittle carbon copy of the assignment slip, bearing a signature he knew by heart:\n[Car 004 Assignment to Rotation · Interior Ministry Quarantine Transfer Program · Authorized by A. Morozov, Grade Three Dispatcher, Freight Center]",
    ("5-2", "签字那天半凉不热的午后在脑海里闪回。\n“签了它，本周指标算超额……你妈那一箱药明早送进你们楼……”"):
        "That half-warm afternoon in the dispatch office flashed back in fragments.\n“Sign it, and this week's quota is over target… your mother's crate of medicine goes up to your building first thing tomorrow…”",
    ("5-2", "莫辛纳甘的背带勒进肩头。阿列克谢盯着那道熟悉的签名，伸出去的手停在半空。"):
        "The Mosin's sling dug into his shoulder. Aleksei stared at the familiar signature, his outstretched hand frozen in mid-air.",
    ("5-2", "如果灰烬同行，它用鼻尖碰了碰阿列克谢垂下的手。他听见门里有个孩子在数数，数到三就停住。"):
        "If Ash was with him, the dog nosed Aleksei's lowered hand. Inside the car, a child counted to three and stopped.",
    ("5-2", "三秒钟的死寂。车门撞歪时，铭牌一侧的铆钉已经崩开。阿列克谢伸手掰下那片摇摇欲坠的黄铜，塞进胸口内袋，贴着妹妹的一寸黑白登记照。"):
        "Three seconds of silence. When the door buckled, the rivets on one side of the plate had torn loose. Aleksei broke off the hanging piece of brass and slipped it inside his coat, against his sister's small black-and-white ID photograph.",
    ("5-2", "她先看见吊在大衣外的铁路工牌。那根挂绳还是她缝过的。她从车厢里探出双手，扣住他的手腕，朝自己身后的黑暗用力一拉。灰鳞掉净的手背冻得通红。"):
        "She saw the railway badge hanging outside his coat first—she had mended that lanyard herself. Reaching out of the car with both hands, she gripped his wrist and pulled him toward the dark behind her. The scales were gone from the backs of her hands, the cold turning the new skin red.",
    ("5-2", "阿列克谢把莫辛纳甘举到肩上，准星停在崖顶的督察身上。他没有开枪。"):
        "Aleksei shouldered the Mosin and settled the sights on the inspector atop the ridge, yet held his fire.",
    ("6-2", "突击队的撞门木撞裂了机房木门。阿列克谢跃出掩体，莫辛纳甘的枪托砸偏了冲锋枪的枪口，左肩中弹。他单膝跪在发射台前，一把扯过麦克风。"):
        "The assault team's ram split the wooden door. Aleksei lunged from cover and knocked a submachine gun aside with the butt of the Mosin, taking a round in his left shoulder. He dropped to one knee before the console and seized the microphone.",
    ("6-2", "阿列克谢把断面岩样举到电台信号灯下。样本上沾着灰黑粉末，没人能说清它是什么。"):
        "Aleksei lifted the rock sample into the glow of the transmitter lamp. Grey-black powder clung to it; no one could say what it was.",
    ("1-4", "哨塔上伫立着一名端枪的清杀队员，在探照灯的背光下显得异常高大威严。风吹过时，那道人影却僵硬得一动不动；若灰烬同行，它甚至没有压低身子，只慢吞吞地从塔下走过。"):
        "On the tower stood an OSK guard with a rifle at the ready, looming unnaturally tall and solemn against the searchlight. When the wind swept past, the figure did not stir; if Ash was with him, the dog did not even lower its body, merely ambling past beneath.",
    ("2-1", "铁窗内侧，一只布满冻疮的年轻女人的手一把抱住了奶粉罐，窗缝里传来 402 室莉莉娅带着哭腔的抽泣：“……谢谢……谢谢……”"):
        "Inside the iron hatch, a young woman's hand, covered in chilblains, closes around the tin. Through the gap comes the sobbing voice of Liliya in Room 402: “...Thank you... thank you...”",
    ("2-1", "六十三岁的柳德米拉大娘正坐在门口的小马扎上，借着楼道里昏暗的应急灯，手里反复数着两张红色的硬纸片。那是区管委新推行的“加配领粮券”，每张券可以换半斤黑麦粉。纸片边缘沾着几滴已经干涸的红漆。"):
        "Sixty-three-year-old Grandmother Lyudmila sits on a small folding stool by the door, counting the same two red cardboard slips over and over in the dim emergency light. They are the District Rationing Committee's new “supplemental ration coupons,” each worth a quarter-kilo of rye flour. Dried drops of red paint cling to their edges.",
    ("2-1", "五岁的外孙女佳娜趴在大娘膝盖上，穿着一件极不合身的旧棉袍，正吸吮着一根发黑的空木勺。"):
        "Her five-year-old granddaughter Jana lies across her knees in an ill-fitting old padded coat, sucking on a blackened empty wooden spoon.",
    ("2-1", "402 楼道门刚才被人泼了红漆，莉莉娅连水房都出不去了。"):
        "Someone threw red paint over the door to Room 402 just now. Liliya can't even get out to the washroom.",
    ("2-1", "那人昨天还帮我修过门轴，今天就被拖进冷库了！可我不写那张条子，佳娜拿什么冲奶？你们谁管过她哭？你妈在六楼好歹有透析液挂着，我外孙女两天没屙出一粒屎，肚子里全咽的是被面上的棉花絮！那两罐洋奶粉是她该得的吗？大家都在喝发霉的黑麦糊，凭什么她家孩子能吃洋粉？我给管委写条子，我换了两斤黑麦面，佳娜今晚能喝上一口稠的……我错哪儿了？你说啊，我错哪儿了？！"):
        "That man fixed my door hinge only yesterday, and today they dragged him off to cold storage! But if I don't write that note, what will Jana have to drink? Which of you ever cared when she cried? Your mother at least has dialysis fluid running on the sixth floor; my granddaughter hasn't passed a thing in two days — all that's in her belly is cotton wadding off the quilt! Those two tins of foreign formula — did she deserve them? Everyone's drinking mouldy rye gruel; why should that family's child get foreign powder? I wrote the Committee a note, I got a kilo of rye flour, and tonight Jana can have one thick mouthful... Where did I go wrong? Tell me — where did I go wrong?!",
    ("2-1", "佳娜被姥姥的喊声吓着了，把小脸埋进大娘怀里，小声嘟囔：“姥姥，不吵……佳娜不饿了……”"):
        "Frightened by Granny's shouting, Jana buries her little face in her grandmother's bosom and mutters softly: “Granny, don't fight... Jana isn't hungry anymore...”",
    ("2-2", "这里早在一个月前就停止了集中供应，整栋建筑被列入“账面清空区”。但阿列克谢知道，老炊事员费奥多尔依然躲在后厨，守着地窖里仅剩的三袋陈化黑麦粒，偷偷给附近滞留的十九个老铁路工熬糊糊。"):
        "Centralized food distribution here stopped a full month ago; the whole building was marked a “ledger-cleared zone.” But Aleksei knows the old cook Fyodor is still hiding in the kitchen, guarding the last three sacks of aged rye in the cellar and quietly boiling gruel for the nineteen old railway workers stranded nearby.",
    ("2-2", "阿列克谢挑开破烂的布帘跨进后厨。灶台边，费奥多尔老爹正蹲在地上用小煤炉煮雪水，磨旧的袖口沾着炉灰。"):
        "Aleksei pushes aside the ragged cloth curtain and steps into the kitchen. By the stove, old Fyodor crouches on the floor, boiling snow water over a small coal brazier, his worn cuffs dusted with stove ash.",
    ("4-1", "阿列克谢伸出戴着胶皮手套的手指，在断面边缘捻起一点粉末，却没能认出它是什么。录音里的咳嗽、断面上的灰尘、台账上的爆破日期，都挨在一起。它们足以证明爆破后矿井出了事，却不足以说明粉尘是什么、病又是怎么来的。"):
        "Aleksei reached out a rubber-gloved finger and rubbed a pinch of powder from the edge of the blast face, unable to tell what it was. The coughing on the tape, the dust on the rock face, and the blast date in the ledger all lined up. They proved something had happened in the mine after the blast, yet could not say what the dust was or where the illness had come from.",
    ("4-2", "看见背着莫辛纳甘的阿列克谢，博伊科没有去摸手枪，只是疲倦地把额头抵在冰冷的铁桌面上。"):
        "Seeing the Mosin on Aleksei's back, Boyko left his pistol where it was and rested his forehead wearily on the cold steel desk.",
    ("5-1", "浓烟中，六十三岁的柳德米拉大娘被人群踩倒在三楼台阶上。她满脸黑灰，怀里死死护着五岁的外孙女佳娜。"):
        "In the smoke, sixty-three-year-old Grandmother Lyudmila was trampled on the third-flight steps. Her face was black with soot; she shielded her five-year-old granddaughter Jana against her chest.",
    ("5-1", "佳娜趴在阿列克谢的颈窝里，小脸被烟熏得黝黑，小手紧紧拽着阿列克谢的衣领，眼泪在黑灰里冲出两道白痕。她没有哭喊，只是用极细微的声音在阿列克谢耳边呢喃："):
        "Jana lay against Aleksei's neck, her little face black with smoke, her small hands clutching his collar; tears had carved two white tracks through the soot. She did not cry out. She only whispered into his ear, very softly:",
    ("6-1", "老人吸了一口气，将全身一百六十斤的体重狠狠压在管钳手柄上，用自己的胸膛和肩膀压住铜闸，硬生生将断开的万伏电闸压回了通电触槽！"):
        "The old man drew a breath and threw all eighty kilos of his weight onto the handle, pressing his chest and shoulders against the copper blade, forcing the ten-thousand-volt switch back into its live slot.",
    ("0-1", "调度长用指甲剔了剔牙缝，把一张三联复写单推到阿列克谢面前。单子旁边压着区管委后勤科的一页便签，上面盖着褪色的椭圆章：瑞士 409 批腹膜透析浓缩配液，超额留用，一箱。按省着用的法子，这一箱够撑十来天。"):
        "The chief dispatcher picked his teeth with a fingernail and slid a triplicate carbon form across to Aleksei. Beside it lay a District Committee logistics slip stamped with a faded oval seal: Swiss Batch-409 peritoneal dialysis concentrate, excess allocation, one crate. Rationed carefully, it would last about ten days.",
    ("0-1", "内务部要把 004 号闷罐编进铁壳号，走固定循环。送完一批，空车拉回来接下一批。底单在电传机里。你签个字，本周指标算咱们超额。你妈那一箱药，明早头一班吉斯卡车，让杜布罗夫顺道送进你们楼。"):
        "The Interior Ministry is putting Boxcar 004 onto the Buran in fixed rotation — haul a load out, bring the empty car back for the next. The master slip is in the teletype. Sign it and our weekly quota is over target. Your mother's crate of medicine goes into your building on Dubrov's first ZiS truck tomorrow morning.",
    ("0-1", "签字次日清晨，杜布罗夫把那箱配液送到了 602 室。此后 004 号车皮随铁壳号跑了六趟，送完一批，空车就回场。签字十天后，妹妹拉娜在红区外围筛查时被带走。隔天，602 室收到她的红码转运回执：档案编号 0420，去向栏被黑章整个盖住了。"):
        "The next morning Dubrov delivered the crate of fluid to Room 602. Over the next ten days Car 004 ran six loops with the Buran, returning empty each time. Ten days after the signature, Aleksei's sister Lana was taken at a Red Zone screening checkpoint. The following day Room 602 received her red-code transfer receipt: File 0420, the destination blacked out under a heavy stamp.",
    ("1-1", "墙角那个用铁皮外壳包着的寻呼终端突然剧烈蜂鸣起来。午夜 24:00 整，终端上那颗绿色的信号灯骤然亮起，伴随着打字机般干涩的走纸声：\n【第3工人居住区：今日生活必需品及药品配额已全部签收 · 签发人：核算主任 瓦莲京娜】"):
        "In the corner, the tin-cased paging terminal buzzed sharply. At midnight sharp, its green light snapped on as the paper tape clicked out:\n[Workers' Block 3: Today's necessities and medicine quota signed in full · Authorized by Chief Accountant Valentina]",
    ("1-1", "整栋楼的管道里，原本微弱的蒸汽哨声噗地断了。为了保住整栋楼的医疗备电和半截暖气，核算主任瓦莲京娜不得不在午夜前把所有未送达的配额强行勾选为“已签收”。"):
        "In the pipes throughout the building the faint steam whistle gave a puff and stopped. To keep the building's medical backup power and half-heat alive, Chief Accountant Valentina had to tick every undelivered quota as “signed for” before midnight.",
    ("1-4A", "货场换岗时，阿列克谢从煤水塔后绕过一排待报废的配给箱。调度箱背面贴着一张受潮的预编组配车计划单：「铁壳号 · 第 7 次特别运输预编组 · 拟编 004 号闷罐（第三节） · 留观批次 0401—0576，拟核载一百七十六人」。车还没装满发车；阿列克谢从 0401 数到 0420，手指停住了。终到栏只印了「乌拉尔山线 · 销账点」。一个戴蓝袖章的核算员正把没收来的手套、滤芯和烟草重新分堆，手里那本账簿没有一页写着失主的名字。"):
        "During the yard shift change, Aleksei skirted a row of condemned ration crates behind the water tower. Pasted to a dispatch box was a damp pre-consist sheet: “Buran · Special Transport No. 7 (Pre-Consist) · Planned Car 004 (Boxcar Three) · Quarantine Batch 0401–0576, planned load 176 persons.” The train had not filled or departed yet. Aleksei counted from 0401 to 0420 and his finger stopped. The destination line read only “Ural Mountain Line · Closure Point.” A blue-armband clerk was sorting confiscated gloves, filters, and tobacco; not a single page of his ledger bore an owner's name.",
    ("2-1", "白桦林公寓（4 号楼）原本是一栋纺织女工宿舍，与 601、602 室所在的 3 号楼隔着一条二十米宽的积雪内院正面对望。如今整栋楼被四米高的铁丝网和铁皮封板包裹得像一只铁皮棺材，一楼门窗全被厚钢板封死，只在朝东正对内院的墙上留了一个半米见方的铁抽屉窗口，用于每日下午四点前进行物资交接。"):
        "Birch Grove Apartments (Block 4) had once housed textile workers, facing Block 3—where Rooms 601 and 602 stood—across a twenty-meter snow courtyard. Now four-meter barbed wire and sheet iron sealed the building like a tin coffin; every ground-floor window was plated shut save a half-meter iron drawer on the east courtyard wall for four-o'clock handoffs.",
    ("2-3", "我叫帕维尔，在机务段修了一辈子车门，平时也管你们第 3 居住区锅炉房那片的暖气管抢修。费奥多尔把儿子的坎肩给了你，我看见了。下回碰上焊死的门，叫上我。你那根撬棍，得留着接人。"):
        "My name is Pavel. I spent my life fixing railcar doors at the depot, and I patch the heating pipes around Block 3's boiler room too. I saw Fyodor give you his son's vest. Next time you hit a welded door, call me. Keep that crowbar free for pulling people out.",
    ("3-1", "602 室的透析机由于电压骤降发出尖锐的报警蜂鸣。最后一袋从冷库和配给站拼死凑来的透析液在昨夜用尽。"):
        "The voltage drop set the dialysis machine in Room 602 wailing. The last bag of fluid scraped together from cold storage and the ration office ran dry last night.",
    ("3-3", "阿列克谢穿过排污管潜入二号恒温特供库。刺眼的白炽灯下，码放着整齐划一的精制白面粉、整箱的新西兰黄油、带大理石花纹的冷冻牛排，还有半墙印着「409」批次号的瑞士腹膜透析液——跟上个月阿列克谢签单换给母亲的那箱一模一样。"):
        "Aleksei crawled through the drainage duct into Climate Depot Two. Under harsh white bulbs sat neat stacks of fine flour, crates of New Zealand butter, marbled frozen steaks, and half a wall of Swiss peritoneal dialysis crates stamped “409”—identical to the crate he had signed away his conscience for last month.",
    ("3-3", "诺沃斯克的主管道早就烂透了。主脑算得很清楚：煤炭储备只够撑三十天，药品只够供应六百人，而城里焊死在筒子楼里的活人有整整四万。如果不把三万人打成‘已注销’，如果不把他们送进矿坑，全城的蒸汽三天之内就会彻底耗尽。到时候，所有人——包括你、你妈、我和我的女儿，全都会冻死在床板上。三十箱药分给三百人，你信不信今晚半夜他们就能拿菜刀互相把门砸烂？……我不是恶人，莫罗佐夫。恶人早冻死了，留下来的是算账的。把门焊死，牺牲一部分人，剩下的至少能活到开春。"):
        "Novorsk's main steam lines rotted through long ago. The central brain ran the numbers: coal for thirty days, medicine for six hundred, and forty thousand living bodies welded inside apartment blocks. Without writing thirty thousand off as closed files and sending them into the mine, the city's steam dies in three days—and everyone, you, your mother, me, and my daughter, freezes on their beds. Divide thirty crates among three hundred and they'll hack each other's doors down with cleavers by midnight. I'm no villain, Morozov. The villains froze first; only the bookkeepers are left. Sacrifice part, and the rest reach spring.",
    ("4-0", "我去鹰嘴崖上头的老道岔。你去 3 号矿坑拆你的线，我拦我的车。"):
        "I'll head for the old switch above Eagle's Crag. You cut their wires in Pit No. 3; I'll stop their train.",
    ("5-1", "阿列克谢用湿毛巾捂住口鼻——确认六楼的母亲已由外侧检修平台转交到背风门房照看后，他立刻折返冲进三楼浓烟，一把抓住了倒地老人的胳膊。"):
        "Pressing a wet towel to his face—having already carried Mother down the exterior platform from the sixth floor into shelter at the gatehouse—Aleksei plunged back into the third-floor smoke and caught the fallen old woman by the arm.",
    ("5-1", "底楼大门前，正在锅炉房旁抢修爆裂暖气管的七级老钳工帕维尔老爹拉着便携乙炔气割车冲了过来，半跪在雪地里顶着浓烟疯狂灼烧着焊死横梁的钢骨！"):
        "Outside the ground-floor exit, Grade-7 fitter Pavel—who had been patching burst heating pipes by the boiler house—wheeled over his portable acetylene torch cart, knelt in the snow, and burned into the welded steel beam through the smoke.",
    ("5-1", "火星四溅，最后一块焊点在铁锤的猛击下断裂。上百名满脸黑灰的居民终于撞开铁门，像潮水一样跌滚进室外的暴风雪中。若灰烬同行，它会在雪地里迎上去，咬住佳娜的棉袄后摆，把女孩带到避风处；随后住户们伸手接过孩子，护进人群。更多工人抄起铁锹铲雪压住了低层明火——一二楼窗框熏得乌黑，六楼主体总算保住了。"):
        "Sparks showered as the final weld gave under a sledgehammer. Over a hundred soot-blackened residents broke through the iron door into the blizzard. If Ash was along, the dog caught Jana's coat hem and led her out of the wind into neighbors' arms. Workers shoveled snow onto the ground-floor flames; the lower windows charred black, but the sixth floor held.",
    ("5-1", "没人欢呼。有人把伤者扶到背风处，有人一遍遍叫邻居的名字，确认没人留在楼里。有人抬头望向熏黑的低层窗子，往前走了半步，又停住。阿列克谢手里攥着那张熏黑的领粮券，纸边被汗和雪揉成了灰。没人说话，只有孩子的咳嗽和残留木料在雪水里的滋滋声。"):
        "Nobody cheered. They moved the injured out of the wind and called neighbors' names to make sure no one remained inside. Someone looked up at the blackened lower windows, took half a step, and stopped. Aleksei held the scorched ration slip until sweat and snow rubbed its edges to ash. Only a child's cough and wet embers hissing broke the quiet.",
    ("5-1", "有人从门房抱出一台旧电台，旋钮刚转过内务部频段，喇叭里便炸出一串急促的呼叫：布拉风号在鹰嘴崖弯道脱轨，疑似老道岔被人恶意扳动！押运目标未清点。附近肃清小队立即集合，封锁检修线；发现幸存者，就地清除。"):
        "Someone carried an old radio out of the gatehouse. On the Interior Ministry band, urgent calls crackled: the Buran had derailed on the Eagle's Crag bend—old switch suspected tampered with! Transport unaccounted for; nearby OSK squads assemble, seal the service line, eliminate survivors on sight.",
    ("5-2", "装甲列车“布拉风号”歪倒在谷底，黑烟从破碎的车窗中翻滚而出，沉重的铸铁转向架断成数截，高压气刹管道发出嘶嘶的漏气声。高处弯道信号灯旁，一道枯瘦的身影提着防风灯晃了两下，很快被风雪吞没。"):
        "The armored train Buran lay tilted across the valley floor, black smoke rolling from shattered windows, bogies snapped and air brakes hissing. High by the bend signal lamp, a spare figure swung a storm lantern twice before vanishing into the snow.",
    ("6-2", "> 播出姓名　最先传进每家每户卧室的是一阵刺啦电流声、门外撞门声，还有配电盘那头压不住的高压电弧爆响。发射机吞掉了拉娜姓氏的头一个字；她扶稳话筒，嗓子发劈，字却喊得清清楚楚。"):
        "With names aired: what first reaches every bedroom is crackling static, battering at the door, and the sharp arc of the breaker panel. The transmitter clips the first syllable of Lana's surname; steadying the mic, her voice cracks, yet every word comes through.",
    ("6-2", "别关！我是铁路医院的拉娜·莫罗佐娃，第 3 居住区 3 号楼 602 室，档案号 0420——上个月十七号被铁壳号拉走的！我还活着！"):
        "Don't switch off! I'm Lana Morozova from the railway hospital—Block 3, Building 3, Room 602, File 0420—taken on the Buran on the seventeenth of last month! I'm still alive!",
    ("6-2", "第 9 居住区 2 号楼的！我是机务段二车间的格里沙，0481！媳妇你听着，我没疯！灰鳞病不是绝症，发烧第四天退下去，手上的鳞自己就掉！别再信什么乌拉尔山线疗养所了！今晚他们拉了一百七十六个退烧的活人，开去鹰嘴崖 3 号矿坑，拿铝热剂准备把洞炸塌活埋！"):
        "Block 9, Building 2! I'm Grisha from Depot Shop Two, File 0481! Listen to me, wife—I didn't go mad! Grey Scale isn't fatal; on day four the fever breaks and the scales peel off! Don't believe a word about any Ural Mountain sanatorium! Tonight they loaded a hundred and seventy-six recovered living people for Pit No. 3 at Eagle's Crag to bury us alive with thermite!",
    ("6-2", "我是安娜，档案号 0419。我在车厢里亲眼见他们退烧！发烧的人不是疯子，铁壳号从来没开去过疗养所。"):
        "I'm Anna, File 0419. I watched their fevers break inside that boxcar! The sick aren't monsters—the Buran never went to any sanatorium.",
    ("6-2", "听着，我是松林庄园茹科夫专员的女儿，叶莲娜！你们每天早上抹窗台，那层油腻腻洗不掉的黑雪不是煤烟——那是松林庄园二号恒温库二十六度的焚化炉烧出来的！你们为了半勺发霉黑麦糊互相写条子，他们今晚刚把整推车进口退烧药、透析液和冷冻牛排铲进炉子！你们楼里半夜掐掉的暖气，全烧在松林庄园里！"):
        "Listen—I'm Yelena, Commissioner Zhukov's daughter! That greasy black snow you wipe off your windowsills every morning isn't coal soot—it comes out of the twenty-six-degree incinerator in Pine Manor's Depot Two! While you inform on each other for half a spoon of moldy rye, tonight they shoveled whole carts of imported fever medicine, dialysis fluid, and frozen steak into the furnace! The heat cut from your blocks at midnight burns in Pine Manor!",
    ("6-2", "古丽娅把从 3 号矿坑带回来的、外壳摔裂的便携磁带录音机直接贴在话筒铁网上按下播放。全城三千只喇叭同时震响地下钻机声与矿工的咳血尖叫：「瓦尼亚，带你弟跑！打穿了……不是煤粉，吸进去胸口就烧！」"):
        "Gulya presses the cracked surveyor's tape recorder from Pit No. 3 straight against the microphone grille and hits play. Across three thousand speakers, underground drills and a miner's choking scream echo through the town: “Vanya, take your brother and run! We broke through... it isn't coal dust—it burns your chest!”",
    ("6-2", "我是原铁路医院副院长梁诺夫。十月献礼那天，3 号矿坑温压爆破炸穿冻土，震出的休眠致病孢子顺着煤车吹进全城。我交过三十七例退烧自愈病历，督察专员连翻都没翻就扔进了碎纸炉——因为前四千个被铁壳号拉走的人，账已经平了。"):
        "I am Dr. Leonov, former deputy chief of the railway hospital. For the October quota, thermobaric blasting in Pit No. 3 breached the permafrost and blew dormant spores across the city on the coal cars. I submitted thirty-seven complete recovery charts; the inspector threw them into the incinerator unread—because the first four thousand taken by the Buran had already been balanced off the books.",
    ("6-2", "他嘴里呛着血沫，把那块沾血的 004 号黄铜铭牌重重拍在话筒铁网上，全城喇叭爆出一阵金属长啸："):
        "Choking on blood, he slaps the bloodstained brass Car-004 plate against the microphone grille, sending a shriek of metal across the entire city:",
    ("6-2", "我是货运站三级调度员阿列克谢！你们别以为低头听话就能熬到开春！上个月七号，为了给我妈换一箱透析液，我亲手签了 004 号闷罐的入编单，想着少管闲事、把别人送上去就能保住自家——十天后，那节车皮回来，把我亲妹妹锁了进去！"):
        "I'm Aleksei, Grade-3 Freight Dispatcher! Don't think keeping your head down will carry you to spring! On the seventh of last month, for a crate of dialysis fluid for my mother, I signed Car 004 into rotation—telling myself if I kept quiet and sent strangers on, my own would live. Ten days later that car came back and locked my sister inside!",
    ("6-2", "阿列克谢翻开浸透血的《双面工作日志》背面，指节发白："):
        "Aleksei turns to the blood-soaked back page of his double-sided logbook, knuckles white:",
    ("6-2", "你们还信午夜十二点那颗假绿灯吗？！冷库三号柱底下，锅炉房的谢尔盖明明喘着气，女儿玛丽亚冻死在他怀里，打卡机打出来是零，连块裹尸布都不给！\n东街食堂老费奥多尔的儿子瓦西里，机务段二十岁的司炉工，高烧没退透，我吓坏了拿砍骨刀劈死了他——他咽气前眼睛清了，只喊了一句渴！\n还有我隔壁 601 室的柳德米拉大娘，写举报条换了两张领粮券，以为听话就能让外孙女活下来——今晚一楼配电室起火，消防门从外头焊着半吨工字钢，管委喇叭让人就地等待，她连楼道都没爬出去！"):
        "Still trust that fake midnight green light?! Behind Column 3 at cold storage, Sergey from the boiler room was still breathing with his frozen daughter Maria in his arms—the scanner read zero and refused him a rag to wrap her in!\nOld Fyodor's son Vasily at East Street Canteen, twenty years old, a depot stoker—I panicked before his fever finished breaking and killed him with a cleaver. Before he died his eyes cleared, and all he asked for was water!\nAnd Grandmother Lyudmila next door in 601, who wrote an informer's note for two ration coupons hoping obedience would save her granddaughter—tonight the ground-floor electrical room caught fire, half a ton of steel beam welded the exit shut, the Committee speaker told everyone to stay indoors, and she never made it out of the stairwell!",
    ("6-2", "配电盘方向爆出一团蓝白电火，帕维尔嗓子里挤出一声变了调的闷吼，喇叭信号剧烈卡顿。阿列克谢回头看了一眼电弧里浑身冒焦烟的老钳工，嗓子彻底哑劈："):
        "Blue-white fire erupts from the breaker panel; a hoarse groan tears out of Pavel as the signal stutters violently. Looking back at the smoking old fitter pinned to the live blade, Aleksei's voice breaks raw:",
    ("6-2", "机务段的老钳工帕维尔，正在这儿拿自个儿身子压着万伏铜闸给你们送电！鹰嘴崖雪沟里还有一百多个退了烧、没来得及走完的亲人冻在雪里！清杀队的车已经封山了——今晚要是不把门砸开，明早天一亮铁壳号修好，下一趟门框上写的就是你们家门牌号！"):
        "Old Pavel from the locomotive depot is holding the ten-thousand-volt copper switch closed with his own body right now to keep this signal alive! Over a hundred recovered husbands, sons, and sisters are freezing in the snow trenches at Eagle's Crag while OSK seals the mountain! If you don't break your doors tonight, by dawn the Buran will be repaired—and the next run will have your apartment number on the frame!",
    ("6-2", "啪的一声，配电盘彻底炸黑。全城三千只铁皮喇叭齐刷刷断了声。四五秒的死寂之后，机务段宿舍里一个老钳工把铁茶缸摔在地上，拎起门后道钉撬棍拉开了反锁的防盗门。各居住区一扇接一扇防盗门接连打开，有人攥着从抽屉翻出来的红码回执，有人拎着撬棍、大锤和斧头，朝主铁闸与 302 山顶涌去。"):
        "With a sharp crack, the breaker panel blows dark. Three thousand rusted speakers fall silent at once. After four seconds of dead quiet, an old fitter in the depot barracks smashes his tin mug on the floor, grabs a rail crowbar, and throws back his bolted door. Block by block, iron doors swing open; some grip red-code transfer slips pulled from drawers, others hoist crowbars, sledges, and axes, surging toward the main gate and Tower 302.",
    ("6-2", "主关卡高墙的探照灯旁，十九岁的年轻清杀兵帕沙端着 AKM，听着耳麦里督察嘶声狂吼「全都打死」。他盯着最前排满脸黑灰、高举红码回执的老头，左手摸了摸兜里那张空阿司匹林锡纸，松开扳机，把枪口慢慢垂向了雪地。"):
        "Beside the main gate searchlight, nineteen-year-old OSK recruit Pasha grips his AKM as the inspector screams 'Shoot them all!' through his headset. Watching a soot-faced old man at the front raise a crumpled red-code receipt, Pasha touches the empty aspirin foil in his pocket, lifts his finger off the trigger, and lowers his barrel toward the snow.",
    ("6-2", "南库 3 号柱，谢尔盖还活着；他的女儿玛丽亚昨夜冻死了。账本把他们都记成零，可他们都有名字！\n白桦林 402 室，莉莉娅！活人！\n东街食堂，瓦西里！死前喊的是渴！不是怪物，是活人！\n601 室，柳德米拉！她为了外孙女告密，换来的券连门都出不去！"):
        "Column 3, South Depot — Sergey is still alive; his daughter Maria froze to death last night. The ledger wrote them both down as zero, yet they both have names!\nRoom 402, Birch Grove — Liliya! Alive!\nEast Street Canteen — Vasily! What he cried out as he died was “Thirsty!” Not a monster — a living man!\nRoom 601 — Lyudmila! She informed on a neighbour for her granddaughter, and the coupon she got in return wouldn't even get her out the door!",
}

ENGLISH_TITLE_OVERRIDES = {
    "3-2": "The Black Market and Old Ivan's Route Map",
    "3-2A": "4.17 MHz and the Old Signal Workshop",
}

# Every named speaker is explicit. An empty portrait key means the character has
# no matching bust yet; it must not silently borrow Aleksei's face.
SPEAKERS = {
    "旁白 / 阿列克谢": "aleksei",
    "旁白": "aleksei",
    "阿列克谢": "aleksei",
    "调度长": "dispatcher",
    "“老轨”伊万": "ivan",
    "老轨伊万": "ivan",
    "老轨伊万（列车长）": "ivan",
    "卡佳妈妈": "katya",
    "回退期的母亲": "katya",
    "切尔诺夫中士": "chernov",
    "谢尔盖": "sergei",
    "核算员扎哈尔": "zakhar",
    "核算员": "accountant",
    "柳德米拉大娘": "lyudmila",
    "费奥多尔": "fyodor",
    "费奥多尔老爹": "fyodor",
    "瓦西里": "vasily",
    "帕沙": "pasha",
    "清杀队新兵帕沙": "pasha",
    "古丽娅": "gulya",
    "古丽娅医生": "gulya",
    "梁诺夫医生": "leonov",
    "梁诺夫": "leonov",
    "安娜": "anna",
    "安娜（0419）": "anna",
    "拉娜": "lana",
    "拉娜（0420）": "lana",
    "叶莲娜": "yelena",
    "茹科夫专员": "zhukov",
    "假药贩": "medicine_seller",
    "博伊科": "boyko",
    "佳娜": "jana",
    "帕维尔老爹": "pavel",
    "帕维尔": "pavel",
    "督察专员": "osk",
    "清杀队": "osk",
    "车工格里沙": "",
}

SCENE_RE = re.compile(r"^### 【场次\s*([^：:]+)[：:](.*?)】\s*$")
SPEAKER_RE = re.compile(r"^\*\*(.+?)\*\*\s*$")


def infer_mood(text: str, stage: str = "") -> str:
    sample = stage + text
    if re.search(r"怒吼|嘶吼|尖叫|咆哮|狂奔|猛地|狠狠|扑向|爆炸|枪声|开火|决绝|怒斥|撕裂|挣扎|！！！|！！", sample):
        return "intense"
    if re.search(r"泪|哭|悲|死|冻死|孤|无声|凄|绝望|害怕|疼|痛|告别|哀|失去|不再|眼眶|哽咽|伤口", sample):
        return "sad"
    return "calm"


def split_paragraphs(lines: list[str]) -> list[str]:
    paragraphs: list[str] = []
    current: list[str] = []
    for raw in lines:
        if raw.strip():
            current.append(raw.rstrip())
        elif current:
            paragraphs.append("\n".join(current).strip())
            current = []
    if current:
        paragraphs.append("\n".join(current).strip())
    return paragraphs


def parse_scenes(markdown: str) -> list[dict]:
    lines = markdown.splitlines()
    starts: list[tuple[int, str, str]] = []
    for i, line in enumerate(lines):
        match = SCENE_RE.match(line)
        if match:
            starts.append((i, match.group(1).strip(), match.group(2).strip()))
    scenes: list[dict] = []
    for n, (start, scene_id, title) in enumerate(starts):
        end = starts[n + 1][0] if n + 1 < len(starts) else len(lines)
        body = lines[start + 1 : end]
        for i, line in enumerate(body):
            if line.startswith("## "):
                body = body[:i]
                break

        dialogue: list[dict] = []
        choice_lines: list[str] = []
        speaker = "旁白 / 阿列克谢"
        stage = ""
        in_choices = False
        for paragraph in split_paragraphs(body):
            if paragraph.startswith(("---", "> **演出备注**")):
                continue
            if re.match(r"^\*\*【(?:抉择|终局闸)", paragraph):
                in_choices = True
            if in_choices:
                choice_lines.append(paragraph)
                continue
            if paragraph.startswith("### ") or paragraph.startswith("## "):
                continue
            paragraph_lines = paragraph.splitlines()
            first_line = paragraph_lines[0].strip() if paragraph_lines else ""
            speaker_match = SPEAKER_RE.match(first_line)
            if speaker_match:
                candidate = speaker_match.group(1).strip()
                if candidate.startswith("【") or candidate.startswith("👉"):
                    in_choices = True
                    choice_lines.append(paragraph)
                    continue
                if candidate in SPEAKERS or not candidate.endswith(("。", "！", "？", ".", "!", "?")):
                    speaker = candidate
                    paragraph_lines = paragraph_lines[1:]
                else:
                    paragraph_lines[0] = candidate
            content_lines: list[str] = []
            for raw_line in paragraph_lines:
                row = raw_line.strip()
                if not row:
                    continue
                if row.startswith(("（", "(")) and row.endswith(("）", ")")):
                    stage = (stage + " " + row).strip()
                else:
                    content_lines.append(row)
            text = "\n".join(content_lines).replace("\r", "").strip()
            text = re.sub(r"\n+", "\n", text)
            text = re.sub(r"\*\*(.*?)\*\*", r"\1", text)
            text = re.sub(r"(?<!\*)\*(?!\*)(.*?)\*(?!\*)", r"\1", text)
            text = text.replace("`", "")
            if not text:
                continue
            dialogue.append({
                "w": speaker,
                "role": SPEAKERS.get(speaker, "__UNMAPPED__"),
                "mood": infer_mood(text, stage),
                "zh": text,
                "stage": stage,
            })
            # An explicit speaker label applies to one dialogue block. The next
            # unlabelled paragraph is narration, even within the same scene.
            speaker = "旁白 / 阿列克谢"
            stage = ""
        scenes.append({
            "id": scene_id,
            "title": title,
            "lines": dialogue,
            "choices_markdown": "\n\n".join(choice_lines).strip(),
        })
    return scenes


def load_existing_dialogue() -> dict:
    """Read reviewed English translations keyed by scene id and line identity."""
    if not DATA_OUT.exists():
        return {}
    try:
        data = json.loads(DATA_OUT.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"WARN: cannot read existing dialogue for translation preservation: {exc}",
              file=sys.stderr)
        return {}
    existing: dict[str, dict] = {}
    for scene_id, scene in data.get("scenes", {}).items():
        lines: dict[tuple[str, str, str, str], str] = {}
        for line in scene.get("lines", []):
            en = str(line.get("en", "")).strip()
            if en:
                key = (
                    str(line.get("w", "")),
                    str(line.get("role", "")),
                    str(line.get("zh", "")).strip(),
                    str(line.get("stage", "")).strip(),
                )
                lines[key] = en
        existing[str(scene_id)] = {
            "title_en": str(scene.get("title_en", "")).strip(),
            "lines": lines,
        }
    return existing


def make_outputs(scenes: list[dict], existing: dict | None = None) -> tuple[str, str]:
    # 按「场景 id + 说话者 + 中文原文 + 舞台说明」回填译文，避免插行后错配。
    existing = existing or {}
    for scene in scenes:
        prior = existing.get(scene["id"], {})
        if scene["id"] in ENGLISH_TITLE_OVERRIDES:
            scene["title_en"] = ENGLISH_TITLE_OVERRIDES[scene["id"]]
        elif prior.get("title_en"):
            scene["title_en"] = prior["title_en"]
        for line in scene["lines"]:
            key = (
                str(line.get("w", "")),
                str(line.get("role", "")),
                str(line.get("zh", "")).strip(),
                str(line.get("stage", "")).strip(),
            )
            en = ENGLISH_OVERRIDES.get((scene["id"], line["zh"]))
            if not en:
                en = prior.get("lines", {}).get(key)
            if en:
                line["en"] = en
    data = {
        "source": "docs/zh/Z年纪事_全量文学剧本_去AI重排整合版.md",
        "moods": sorted(ALLOWED_MOODS),
        "speakers": SPEAKERS,
        "scenes": {scene["id"]: scene for scene in scenes},
    }
    json_text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    output = [
        "# 《Z年纪事：凛冬铁轨》全量对话剧本",
        "",
        "> 本文件由 `godot_project/tools/sync_story_dialogue.py` 从全量文学剧本同步生成。",
        "> 场景正文、选择分支和角色对白以文学剧本为准；每句对白标注 Godot 说话者映射与 calm / sad / intense 情绪。",
        "> 人物映射为空表示角色当前没有专属胸像，游戏不会错误显示阿列克谢的头像。",
        "",
        f"场景数：{len(scenes)}。",
        "",
    ]
    for scene in scenes:
        output.extend([f"## [{scene['id']}] {scene['title']}", ""])
        for i, line in enumerate(scene["lines"], 1):
            role = line["role"]
            role_label = role if role else "无专属胸像"
            text = line["zh"].replace("\n", "\n    ")
            output.append(f"{i:02d}. **{line['w']}**（{line['mood']} / {role_label}）：{text}")
        if scene["choices_markdown"]:
            output.extend(["", "### 原剧本选择与分支", "", scene["choices_markdown"]])
        output.append("")
    return json_text, "\n".join(output).rstrip() + "\n"


def godot_speaker_map() -> dict[str, str]:
    hud = (GODOT / "scripts/CampaignHUD.gd").read_text(encoding="utf-8")
    match = re.search(r"const STORY_SPEAKERS := \{(.*?)\n\}", hud, re.S)
    if not match:
        return {}
    return dict(re.findall(r'"([^"]+)"\s*:\s*"([^"]*)"', match.group(1)))


def validate(scenes: list[dict], json_text: str, transcript_text: str) -> list[str]:
    errors: list[str] = []
    scene_ids = [scene["id"] for scene in scenes]
    if len(scene_ids) != len(set(scene_ids)):
        errors.append("canonical script contains duplicate scene IDs")
    if not scenes:
        errors.append("canonical script contains no scene IDs")
    data = json.loads(json_text)
    transcript_ids = re.findall(r"^## \[([^\]]+)\] ", transcript_text, re.M)
    if scene_ids != transcript_ids:
        errors.append("transcript scene IDs do not exactly match the canonical script")
    if list(data["scenes"].keys()) != scene_ids:
        errors.append("Godot JSON scene IDs do not exactly match the canonical script")
    hud_speakers = godot_speaker_map()
    for scene in scenes:
        for index, line in enumerate(scene["lines"], 1):
            speaker = line["w"]
            if line["mood"] not in ALLOWED_MOODS:
                errors.append(f"{scene['id']} line {index}: invalid mood {line['mood']}")
            if not line["zh"].strip():
                errors.append(f"{scene['id']} line {index}: empty line")
            if speaker not in SPEAKERS:
                errors.append(f"{scene['id']} line {index}: speaker missing from sync map: {speaker}")
            if speaker not in hud_speakers:
                errors.append(f"{scene['id']} line {index}: speaker missing from CampaignHUD: {speaker}")
            elif hud_speakers[speaker] != SPEAKERS.get(speaker):
                errors.append(f"{scene['id']} line {index}: speaker role mismatch: {speaker}")
            if line["role"] == "__UNMAPPED__":
                errors.append(f"{scene['id']} line {index}: unmapped speaker: {speaker}")
            if line["role"] not in PORTRAIT_ROLES and line["role"] != "":
                errors.append(f"{scene['id']} line {index}: unknown portrait role {line['role']}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--sync", action="store_true", help="regenerate the Godot JSON and Markdown transcript")
    mode.add_argument("--check", action="store_true", help="verify scene metadata and complete English dialogue")
    args = parser.parse_args()
    source = SOURCE.read_text(encoding="utf-8")
    scenes = parse_scenes(source)
    existing = load_existing_dialogue()
    json_text, transcript_text = make_outputs(scenes, existing)
    if args.sync:
        DATA_OUT.parent.mkdir(parents=True, exist_ok=True)
        DATA_OUT.write_text(json_text, encoding="utf-8")
        TRANSCRIPT_OUT.write_text(transcript_text, encoding="utf-8")
        print(f"Synced {len(scenes)} scenes -> {DATA_OUT.relative_to(ROOT)} and {TRANSCRIPT_OUT.name}")
    elif DATA_OUT.read_text(encoding="utf-8") != json_text:
        print("FAIL: Godot dialogue JSON is out of sync; run --sync", file=sys.stderr)
        return 1
    elif TRANSCRIPT_OUT.read_text(encoding="utf-8") != transcript_text:
        print("FAIL: full dialogue script is out of sync; run --sync", file=sys.stderr)
        return 1
    errors = validate(scenes, json_text, transcript_text)
    if args.check:
        for scene in scenes:
            for index, line in enumerate(scene["lines"], 1):
                if not line.get("en", "").strip():
                    errors.append(f"{scene['id']} line {index}: missing English dialogue")
    if errors:
        for error in errors:
            print("FAIL:", error, file=sys.stderr)
        return 1
    if args.check:
        print(f"PASS: {len(scenes)} scene IDs; all {sum(len(s['lines']) for s in scenes)} lines have mapped speakers, valid moods, and English dialogue.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
