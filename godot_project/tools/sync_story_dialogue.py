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
    ("3-2", "这里是诺沃斯克-17 最后的地下黑市。废弃机车库的铁轨间挤着帆布棚、补锅摊和换药的柜台；炉火把棚顶熏黑，几处灯还亮着，摊主敲打零件的声音一直没停。清杀队的巡逻车只在外围绕行——棚户巷窄，废车和岔道多，灯一照进去，反倒成了私兵的靶场。几名拿旧步枪和道钉枪的守卫看住出入口，狂暴者闯近时，他们就鸣枪把人赶回铁轨另一侧。"):
        "This is the last underground market in Novorsk-17. Canvas stalls, repair benches, and medicine counters crowd the tracks between abandoned locomotives. Stove smoke blackens the roofs; a few lamps still burn, and stallholders keep hammering at parts. OSK patrol trucks circle the perimeter but do not enter the narrow lanes and branching rows of derelict cars. Armed guards with old rifles and rail spikes watch the entrances, driving Rabid back across the tracks when they come near.",
    ("3-2", "这里谈不上富足，但比配给站更像一个还在运转的地方：有人修鞋、有人磨刀，也有人拿半袋煤换一把抗生素。被户籍簿和配给表一笔划掉的人，都挤在这片黑区里，靠交换、修补和彼此守夜撑下去。"):
        "There is no real abundance here, but the place feels more alive than the ration office: someone repairs boots, someone sharpens knives, someone trades half a sack of coal for antibiotics. People crossed out of the census and ration ledgers crowd into this black zone, surviving by barter, repairs, and keeping watch for one another.",
    ("3-2", "几个药贩子围在一台老式矿石收音机旁。短波 6.66 MHz 上反复传出黑市商贩的买卖暗号：【六六六……土豆换鳞粉……烙铁保平安……】。那是摊主招揽生意的呼号，不是求救信号。"):
        "A few medicine sellers crowd around an old crystal radio. On shortwave 6.66 MHz, the black-market traders repeat their barter code: [Six-six-six... potatoes for scale-powder... the branding iron keeps you safe...]. It is a call for business, not a distress signal.",
    ("3-2", "几个药贩子围在一台老式矿石收音机旁。短波 6.66 MHz 上反复传出黑市商贩的买卖暗号：【六六六……土豆换鳞粉……烙铁保平安……】那是摊主招揽生意的呼号，不是求救信号。"):
        "A few medicine sellers crowd around an old crystal radio. On shortwave 6.66 MHz, the black-market traders repeat their barter code: [Six-six-six... potatoes for scale-powder... the branding iron keeps you safe...]. It is a call for business, not a distress signal.",
    ("3-2", "喊什么喊！烫成三级烧伤，清杀队的刮片枪就测不出反应！这就叫‘工业事故’，懂不懂？不然明早直接拉上铁壳号！"):
        "What are you yelling about? Burned that badly, their scraper won't register anything. That's an ‘industrial accident,’ understand? Otherwise, they'll put you straight on the Buran in the morning!",
    ("3-2", "小子，内务部特勤连押的是一百七十六个退了烧的人。疗养所是写给家属看的。铁壳号真要去鹰嘴崖 3 号废矿。列车一进矿区，他们就封死洞口，把人和账一道抹掉。发车时刻我不知道，只有西站调度室那道盖红章的令上有。"):
        "Kid, the OSK special unit is escorting a hundred and seventy-six people whose fevers have broken. The sanatorium is what they tell the families. The Buran is really headed to the abandoned Pit No. 3 at Eagle's Crag. Once the train enters the mine, they will seal the entrance and erase the people along with the records. I don't know the departure time; only the red-stamped order in the West Station dispatch room has it.",
    ("3-2", "我在这条山线上开了二十五年。西站有张检修图，抄出来。车真停在鹰嘴崖，你得先知道从哪儿下到谷底。还有，市场东边那间旧信号检修室，我在 4.17 MHz 上听到过几秒短波回声。清杀队的监听组正在找这段频率，发报的人应该还在附近。"):
        "I've driven this mountain line for twenty-five years. I copied a maintenance map from West Station. If the train stops at Eagle's Crag, you need to know how to get down to the valley. There's something else: I heard a few seconds of shortwave echo at 4.17 MHz from the old signal workshop east of the market. The OSK listening unit is tracking that frequency. Whoever sent it should still be nearby.",
    ("3-2A", "市场地图东侧棚户巷标着一间旧铁路信号检修室。阿列克谢推开门时，收音机的 6.66 MHz 买卖暗号已经听不见了；桌上的短波机却刚从 4.17 MHz 切回静音。电池、手摇发电柄和压在旋钮下的庄园平面图说明，这个固定发射点已用了很久。内务部的监听组也在追这段频率，附近每多响几秒，搜查圈就会收紧一圈。"):
        "The market map marks an old railway signal workshop in the eastern shanty lane. When Aleksei opens the door, the traders' 6.66 MHz code is gone; the shortwave set on the table has just gone silent from 4.17 MHz. Batteries, a hand crank, and a manor plan pressed under the dial show that this fixed transmission point has been in use for a long time. OSK's listening unit is tracking the frequency; every few seconds on air tightens the search around it.",
    ("3-2A", "门后的女人没有举枪。她先关掉发射机，再把监听耳机摘下来。她是茹科夫专员的女儿叶莲娜，也是这条秘密广播的架设者。她用低功率的 4.17 MHz 短波，断续向城外的医疗救援频道通报退烧者仍然活着；内务部正沿着这段频率测向搜查。她把发射点固定在这间旧信号检修室，也保留了一条从排污检修管进入松林庄园的路线。"):
        "The woman behind the door does not raise a gun. She switches off the transmitter and removes her headphones. She is Yelena, Commissioner Zhukov's daughter, and the one who built the secret broadcast. In brief, low-power bursts on 4.17 MHz, she tells a medical rescue channel outside the city that those whose fevers broke are still alive. OSK is triangulating the frequency. She keeps the transmitter in this fixed workshop and has preserved a route into Pine Manor through the drainage duct.",
    ("3-2A", "你知道他们已经在追这段频率了吗？"):
        "You know they're already tracking this frequency?",
    ("3-2A", "我播了很多次。终于有人回话，我却先把发射机关了。我父亲把账本和第三节的记录锁在庄园里。排污管格栅松了，我带你进去。"):
        "I've sent the message many times. When someone finally answered, I shut the transmitter off first. My father has the ledgers and Boxcar Three's records locked in the manor. The drainage grate is loose. I'll take you in.",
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
    ("2-4", "我是安娜，档案号 0419。清杀队来留观站押人时，我烧到休克，被当成死人丢在站台上。梁医生和古丽娅发现我还有气，把我带回疗养院。高烧时我怕伤人，才用皮带把自己绑在床栏上。"):
        "I'm Anna, file 0419. When the OSK came to take people from the observation ward, I went into shock from the fever and collapsed on the platform. They left me there for dead. Dr. Leonov and Gulya found I was still breathing and brought me back to the sanatorium. I was afraid I'd hurt someone in the fever, so I strapped myself to the bed rail.",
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
