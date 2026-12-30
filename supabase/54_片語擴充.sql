-- 片語擴充：新增 528 個片語（含意思、例句、成分、變化形），產生於 2026-12-17。
-- source = 'ai'、verified = false：中文意思和例句是 AI 草稿；level 是用大考字表推的估計值。
-- 只新增：已經存在的 phrase_key 整筆跳過，原本的 100 個不會被動到。整個檔可以重跑。
-- 執行前注意：寫入後 iPhone 會在 6 小時內自己抓到，不用更新 App；
-- 而且目前 App 的同步只加不減（沒處理 deleted_at），已經抓到的手機收不回來，只能改內容。
begin;

create temp table _new_phrases on commit drop as
select r.* from jsonb_to_recordset($payload$
[
{
"phrase_key": "call off",
"phrase": "call off",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：call it off",
"sense_id": "call_off_1",
"meaning_zh": "取消",
"example_en": "They called off the game because of the storm.",
"example_zh": "他們因為暴風雨取消了比賽。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "call"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "call off",
"kind": "base"
},
{
"form_key": "calls off",
"kind": "third"
},
{
"form_key": "calling off",
"kind": "ing"
},
{
"form_key": "called off",
"kind": "past"
},
{
"form_key": "call it off",
"kind": "separated_pronoun"
},
{
"form_key": "call them off",
"kind": "separated_pronoun"
},
{
"form_key": "calls it off",
"kind": "separated_pronoun"
},
{
"form_key": "calls them off",
"kind": "separated_pronoun"
},
{
"form_key": "calling it off",
"kind": "separated_pronoun"
},
{
"form_key": "calling them off",
"kind": "separated_pronoun"
},
{
"form_key": "called it off",
"kind": "separated_pronoun"
},
{
"form_key": "called them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "check out",
"phrase": "check out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：check it out",
"sense_id": "check_out_1",
"meaning_zh": "查看；結帳",
"example_en": "You should check out the new bookstore.",
"example_zh": "你應該去看看那家新書店。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "check"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "check out",
"kind": "base"
},
{
"form_key": "checks out",
"kind": "third"
},
{
"form_key": "checking out",
"kind": "ing"
},
{
"form_key": "checked out",
"kind": "past"
},
{
"form_key": "check it out",
"kind": "separated_pronoun"
},
{
"form_key": "check them out",
"kind": "separated_pronoun"
},
{
"form_key": "checks it out",
"kind": "separated_pronoun"
},
{
"form_key": "checks them out",
"kind": "separated_pronoun"
},
{
"form_key": "checking it out",
"kind": "separated_pronoun"
},
{
"form_key": "checking them out",
"kind": "separated_pronoun"
},
{
"form_key": "checked it out",
"kind": "separated_pronoun"
},
{
"form_key": "checked them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "clean up",
"phrase": "clean up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：clean it up",
"sense_id": "clean_up_1",
"meaning_zh": "清理",
"example_en": "Please clean up the kitchen after lunch.",
"example_zh": "午餐後請把廚房清乾淨。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "clean"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "clean up",
"kind": "base"
},
{
"form_key": "cleans up",
"kind": "third"
},
{
"form_key": "cleaning up",
"kind": "ing"
},
{
"form_key": "cleaned up",
"kind": "past"
},
{
"form_key": "clean it up",
"kind": "separated_pronoun"
},
{
"form_key": "clean them up",
"kind": "separated_pronoun"
},
{
"form_key": "cleans it up",
"kind": "separated_pronoun"
},
{
"form_key": "cleans them up",
"kind": "separated_pronoun"
},
{
"form_key": "cleaning it up",
"kind": "separated_pronoun"
},
{
"form_key": "cleaning them up",
"kind": "separated_pronoun"
},
{
"form_key": "cleaned it up",
"kind": "separated_pronoun"
},
{
"form_key": "cleaned them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "cut down",
"phrase": "cut down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：cut it down",
"sense_id": "cut_down_1",
"meaning_zh": "砍倒；削減",
"example_en": "They cut down the old tree.",
"example_zh": "他們砍倒了那棵老樹。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "cut"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "cut down",
"kind": "base"
},
{
"form_key": "cuts down",
"kind": "third"
},
{
"form_key": "cutting down",
"kind": "ing"
},
{
"form_key": "cut it down",
"kind": "separated_pronoun"
},
{
"form_key": "cut them down",
"kind": "separated_pronoun"
},
{
"form_key": "cuts it down",
"kind": "separated_pronoun"
},
{
"form_key": "cuts them down",
"kind": "separated_pronoun"
},
{
"form_key": "cutting it down",
"kind": "separated_pronoun"
},
{
"form_key": "cutting them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "cut off",
"phrase": "cut off",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：cut it off",
"sense_id": "cut_off_1",
"meaning_zh": "切斷",
"example_en": "The storm cut off our power.",
"example_zh": "暴風雨切斷了我們的電力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "cut"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "cut off",
"kind": "base"
},
{
"form_key": "cuts off",
"kind": "third"
},
{
"form_key": "cutting off",
"kind": "ing"
},
{
"form_key": "cut it off",
"kind": "separated_pronoun"
},
{
"form_key": "cut them off",
"kind": "separated_pronoun"
},
{
"form_key": "cuts it off",
"kind": "separated_pronoun"
},
{
"form_key": "cuts them off",
"kind": "separated_pronoun"
},
{
"form_key": "cutting it off",
"kind": "separated_pronoun"
},
{
"form_key": "cutting them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "do over",
"phrase": "do over",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：do it over",
"sense_id": "do_over_1",
"meaning_zh": "重做",
"example_en": "If the drawing is bad, just do it over.",
"example_zh": "畫不好的話重畫就好。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "do"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "do over",
"kind": "base"
},
{
"form_key": "does over",
"kind": "third"
},
{
"form_key": "doing over",
"kind": "ing"
},
{
"form_key": "did over",
"kind": "past"
},
{
"form_key": "done over",
"kind": "past"
},
{
"form_key": "do it over",
"kind": "separated_pronoun"
},
{
"form_key": "do them over",
"kind": "separated_pronoun"
},
{
"form_key": "does it over",
"kind": "separated_pronoun"
},
{
"form_key": "does them over",
"kind": "separated_pronoun"
},
{
"form_key": "doing it over",
"kind": "separated_pronoun"
},
{
"form_key": "doing them over",
"kind": "separated_pronoun"
},
{
"form_key": "did it over",
"kind": "separated_pronoun"
},
{
"form_key": "did them over",
"kind": "separated_pronoun"
},
{
"form_key": "done it over",
"kind": "separated_pronoun"
},
{
"form_key": "done them over",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "fill in",
"phrase": "fill in",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：fill it in",
"sense_id": "fill_in_1",
"meaning_zh": "填寫；代班",
"example_en": "Please fill in the blanks.",
"example_zh": "請填寫空格。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fill"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "fill in",
"kind": "base"
},
{
"form_key": "fills in",
"kind": "third"
},
{
"form_key": "filling in",
"kind": "ing"
},
{
"form_key": "filled in",
"kind": "past"
},
{
"form_key": "fill it in",
"kind": "separated_pronoun"
},
{
"form_key": "fill them in",
"kind": "separated_pronoun"
},
{
"form_key": "fills it in",
"kind": "separated_pronoun"
},
{
"form_key": "fills them in",
"kind": "separated_pronoun"
},
{
"form_key": "filling it in",
"kind": "separated_pronoun"
},
{
"form_key": "filling them in",
"kind": "separated_pronoun"
},
{
"form_key": "filled it in",
"kind": "separated_pronoun"
},
{
"form_key": "filled them in",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "fill out",
"phrase": "fill out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：fill it out",
"sense_id": "fill_out_1",
"meaning_zh": "填（表格）",
"example_en": "You need to fill out this form.",
"example_zh": "你需要填這張表格。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fill"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "fill out",
"kind": "base"
},
{
"form_key": "fills out",
"kind": "third"
},
{
"form_key": "filling out",
"kind": "ing"
},
{
"form_key": "filled out",
"kind": "past"
},
{
"form_key": "fill it out",
"kind": "separated_pronoun"
},
{
"form_key": "fill them out",
"kind": "separated_pronoun"
},
{
"form_key": "fills it out",
"kind": "separated_pronoun"
},
{
"form_key": "fills them out",
"kind": "separated_pronoun"
},
{
"form_key": "filling it out",
"kind": "separated_pronoun"
},
{
"form_key": "filling them out",
"kind": "separated_pronoun"
},
{
"form_key": "filled it out",
"kind": "separated_pronoun"
},
{
"form_key": "filled them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "fill up",
"phrase": "fill up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：fill it up",
"sense_id": "fill_up_1",
"meaning_zh": "裝滿",
"example_en": "He filled up the bottle with water.",
"example_zh": "他把瓶子裝滿水。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fill"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "fill up",
"kind": "base"
},
{
"form_key": "fills up",
"kind": "third"
},
{
"form_key": "filling up",
"kind": "ing"
},
{
"form_key": "filled up",
"kind": "past"
},
{
"form_key": "fill it up",
"kind": "separated_pronoun"
},
{
"form_key": "fill them up",
"kind": "separated_pronoun"
},
{
"form_key": "fills it up",
"kind": "separated_pronoun"
},
{
"form_key": "fills them up",
"kind": "separated_pronoun"
},
{
"form_key": "filling it up",
"kind": "separated_pronoun"
},
{
"form_key": "filling them up",
"kind": "separated_pronoun"
},
{
"form_key": "filled it up",
"kind": "separated_pronoun"
},
{
"form_key": "filled them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "give away",
"phrase": "give away",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：give it away",
"sense_id": "give_away_1",
"meaning_zh": "贈送；洩露",
"example_en": "She decided to give away her old books.",
"example_zh": "她決定把舊書送人。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "give"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "give away",
"kind": "base"
},
{
"form_key": "gives away",
"kind": "third"
},
{
"form_key": "giving away",
"kind": "ing"
},
{
"form_key": "gave away",
"kind": "past"
},
{
"form_key": "given away",
"kind": "past"
},
{
"form_key": "give it away",
"kind": "separated_pronoun"
},
{
"form_key": "give them away",
"kind": "separated_pronoun"
},
{
"form_key": "gives it away",
"kind": "separated_pronoun"
},
{
"form_key": "gives them away",
"kind": "separated_pronoun"
},
{
"form_key": "giving it away",
"kind": "separated_pronoun"
},
{
"form_key": "giving them away",
"kind": "separated_pronoun"
},
{
"form_key": "gave it away",
"kind": "separated_pronoun"
},
{
"form_key": "gave them away",
"kind": "separated_pronoun"
},
{
"form_key": "given it away",
"kind": "separated_pronoun"
},
{
"form_key": "given them away",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "give back",
"phrase": "give back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：give it back",
"sense_id": "give_back_1",
"meaning_zh": "歸還",
"example_en": "Remember to give back my pen.",
"example_zh": "記得把筆還我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "give"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "give back",
"kind": "base"
},
{
"form_key": "gives back",
"kind": "third"
},
{
"form_key": "giving back",
"kind": "ing"
},
{
"form_key": "gave back",
"kind": "past"
},
{
"form_key": "given back",
"kind": "past"
},
{
"form_key": "give it back",
"kind": "separated_pronoun"
},
{
"form_key": "give them back",
"kind": "separated_pronoun"
},
{
"form_key": "gives it back",
"kind": "separated_pronoun"
},
{
"form_key": "gives them back",
"kind": "separated_pronoun"
},
{
"form_key": "giving it back",
"kind": "separated_pronoun"
},
{
"form_key": "giving them back",
"kind": "separated_pronoun"
},
{
"form_key": "gave it back",
"kind": "separated_pronoun"
},
{
"form_key": "gave them back",
"kind": "separated_pronoun"
},
{
"form_key": "given it back",
"kind": "separated_pronoun"
},
{
"form_key": "given them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "hand out",
"phrase": "hand out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：hand it out",
"sense_id": "hand_out_1",
"meaning_zh": "分發",
"example_en": "The teacher handed out the tests.",
"example_zh": "老師把考卷發下來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hand"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "hand out",
"kind": "base"
},
{
"form_key": "hands out",
"kind": "third"
},
{
"form_key": "handing out",
"kind": "ing"
},
{
"form_key": "handed out",
"kind": "past"
},
{
"form_key": "hand it out",
"kind": "separated_pronoun"
},
{
"form_key": "hand them out",
"kind": "separated_pronoun"
},
{
"form_key": "hands it out",
"kind": "separated_pronoun"
},
{
"form_key": "hands them out",
"kind": "separated_pronoun"
},
{
"form_key": "handing it out",
"kind": "separated_pronoun"
},
{
"form_key": "handing them out",
"kind": "separated_pronoun"
},
{
"form_key": "handed it out",
"kind": "separated_pronoun"
},
{
"form_key": "handed them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "hold up",
"phrase": "hold up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：hold it up",
"sense_id": "hold_up_1",
"meaning_zh": "耽擱；舉起",
"example_en": "The accident held up traffic for an hour.",
"example_zh": "那場車禍讓交通卡了一小時。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hold"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "hold up",
"kind": "base"
},
{
"form_key": "holds up",
"kind": "third"
},
{
"form_key": "holding up",
"kind": "ing"
},
{
"form_key": "held up",
"kind": "past"
},
{
"form_key": "hold it up",
"kind": "separated_pronoun"
},
{
"form_key": "hold them up",
"kind": "separated_pronoun"
},
{
"form_key": "holds it up",
"kind": "separated_pronoun"
},
{
"form_key": "holds them up",
"kind": "separated_pronoun"
},
{
"form_key": "holding it up",
"kind": "separated_pronoun"
},
{
"form_key": "holding them up",
"kind": "separated_pronoun"
},
{
"form_key": "held it up",
"kind": "separated_pronoun"
},
{
"form_key": "held them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "keep up",
"phrase": "keep up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：keep it up",
"sense_id": "keep_up_1",
"meaning_zh": "維持",
"example_en": "Keep up the good work.",
"example_zh": "繼續保持。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "keep up",
"kind": "base"
},
{
"form_key": "keeps up",
"kind": "third"
},
{
"form_key": "keeping up",
"kind": "ing"
},
{
"form_key": "kept up",
"kind": "past"
},
{
"form_key": "keep it up",
"kind": "separated_pronoun"
},
{
"form_key": "keep them up",
"kind": "separated_pronoun"
},
{
"form_key": "keeps it up",
"kind": "separated_pronoun"
},
{
"form_key": "keeps them up",
"kind": "separated_pronoun"
},
{
"form_key": "keeping it up",
"kind": "separated_pronoun"
},
{
"form_key": "keeping them up",
"kind": "separated_pronoun"
},
{
"form_key": "kept it up",
"kind": "separated_pronoun"
},
{
"form_key": "kept them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "leave out",
"phrase": "leave out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：leave it out",
"sense_id": "leave_out_1",
"meaning_zh": "遺漏",
"example_en": "Don't leave out any details.",
"example_zh": "不要漏掉任何細節。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "leave"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "leave out",
"kind": "base"
},
{
"form_key": "leaves out",
"kind": "third"
},
{
"form_key": "leaving out",
"kind": "ing"
},
{
"form_key": "left out",
"kind": "past"
},
{
"form_key": "leave it out",
"kind": "separated_pronoun"
},
{
"form_key": "leave them out",
"kind": "separated_pronoun"
},
{
"form_key": "leaves it out",
"kind": "separated_pronoun"
},
{
"form_key": "leaves them out",
"kind": "separated_pronoun"
},
{
"form_key": "leaving it out",
"kind": "separated_pronoun"
},
{
"form_key": "leaving them out",
"kind": "separated_pronoun"
},
{
"form_key": "left it out",
"kind": "separated_pronoun"
},
{
"form_key": "left them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "let down",
"phrase": "let down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：let it down",
"sense_id": "let_down_1",
"meaning_zh": "使失望",
"example_en": "I promise I won't let down my team.",
"example_zh": "我保證不會讓隊友失望。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "let"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "let down",
"kind": "base"
},
{
"form_key": "lets down",
"kind": "third"
},
{
"form_key": "letting down",
"kind": "ing"
},
{
"form_key": "let it down",
"kind": "separated_pronoun"
},
{
"form_key": "let them down",
"kind": "separated_pronoun"
},
{
"form_key": "lets it down",
"kind": "separated_pronoun"
},
{
"form_key": "lets them down",
"kind": "separated_pronoun"
},
{
"form_key": "letting it down",
"kind": "separated_pronoun"
},
{
"form_key": "letting them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "pass on",
"phrase": "pass on",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：pass it on",
"sense_id": "pass_on_1",
"meaning_zh": "傳遞",
"example_en": "Please pass on the message to your mother.",
"example_zh": "請把這個訊息轉告你媽媽。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pass"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "pass on",
"kind": "base"
},
{
"form_key": "passes on",
"kind": "third"
},
{
"form_key": "passing on",
"kind": "ing"
},
{
"form_key": "passed on",
"kind": "past"
},
{
"form_key": "pass it on",
"kind": "separated_pronoun"
},
{
"form_key": "pass them on",
"kind": "separated_pronoun"
},
{
"form_key": "passes it on",
"kind": "separated_pronoun"
},
{
"form_key": "passes them on",
"kind": "separated_pronoun"
},
{
"form_key": "passing it on",
"kind": "separated_pronoun"
},
{
"form_key": "passing them on",
"kind": "separated_pronoun"
},
{
"form_key": "passed it on",
"kind": "separated_pronoun"
},
{
"form_key": "passed them on",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "pay back",
"phrase": "pay back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：pay it back",
"sense_id": "pay_back_1",
"meaning_zh": "償還",
"example_en": "I will pay back the money on Friday.",
"example_zh": "我星期五會還錢。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pay"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "pay back",
"kind": "base"
},
{
"form_key": "pays back",
"kind": "third"
},
{
"form_key": "paying back",
"kind": "ing"
},
{
"form_key": "paid back",
"kind": "past"
},
{
"form_key": "pay it back",
"kind": "separated_pronoun"
},
{
"form_key": "pay them back",
"kind": "separated_pronoun"
},
{
"form_key": "pays it back",
"kind": "separated_pronoun"
},
{
"form_key": "pays them back",
"kind": "separated_pronoun"
},
{
"form_key": "paying it back",
"kind": "separated_pronoun"
},
{
"form_key": "paying them back",
"kind": "separated_pronoun"
},
{
"form_key": "paid it back",
"kind": "separated_pronoun"
},
{
"form_key": "paid them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "pick out",
"phrase": "pick out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：pick it out",
"sense_id": "pick_out_1",
"meaning_zh": "挑選",
"example_en": "She picked out a dress for the party.",
"example_zh": "她為派對挑了一件洋裝。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pick"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "pick out",
"kind": "base"
},
{
"form_key": "picks out",
"kind": "third"
},
{
"form_key": "picking out",
"kind": "ing"
},
{
"form_key": "picked out",
"kind": "past"
},
{
"form_key": "pick it out",
"kind": "separated_pronoun"
},
{
"form_key": "pick them out",
"kind": "separated_pronoun"
},
{
"form_key": "picks it out",
"kind": "separated_pronoun"
},
{
"form_key": "picks them out",
"kind": "separated_pronoun"
},
{
"form_key": "picking it out",
"kind": "separated_pronoun"
},
{
"form_key": "picking them out",
"kind": "separated_pronoun"
},
{
"form_key": "picked it out",
"kind": "separated_pronoun"
},
{
"form_key": "picked them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "pull down",
"phrase": "pull down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：pull it down",
"sense_id": "pull_down_1",
"meaning_zh": "拉下；拆除",
"example_en": "Please pull down the blinds.",
"example_zh": "請把百葉窗拉下來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pull"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "pull down",
"kind": "base"
},
{
"form_key": "pulls down",
"kind": "third"
},
{
"form_key": "pulling down",
"kind": "ing"
},
{
"form_key": "pulled down",
"kind": "past"
},
{
"form_key": "pull it down",
"kind": "separated_pronoun"
},
{
"form_key": "pull them down",
"kind": "separated_pronoun"
},
{
"form_key": "pulls it down",
"kind": "separated_pronoun"
},
{
"form_key": "pulls them down",
"kind": "separated_pronoun"
},
{
"form_key": "pulling it down",
"kind": "separated_pronoun"
},
{
"form_key": "pulling them down",
"kind": "separated_pronoun"
},
{
"form_key": "pulled it down",
"kind": "separated_pronoun"
},
{
"form_key": "pulled them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "put away",
"phrase": "put away",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：put it away",
"sense_id": "put_away_1",
"meaning_zh": "收好",
"example_en": "Put away your toys before dinner.",
"example_zh": "晚餐前把玩具收好。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "put away",
"kind": "base"
},
{
"form_key": "puts away",
"kind": "third"
},
{
"form_key": "putting away",
"kind": "ing"
},
{
"form_key": "put it away",
"kind": "separated_pronoun"
},
{
"form_key": "put them away",
"kind": "separated_pronoun"
},
{
"form_key": "puts it away",
"kind": "separated_pronoun"
},
{
"form_key": "puts them away",
"kind": "separated_pronoun"
},
{
"form_key": "putting it away",
"kind": "separated_pronoun"
},
{
"form_key": "putting them away",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "put down",
"phrase": "put down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：put it down",
"sense_id": "put_down_1",
"meaning_zh": "放下；記下",
"example_en": "Put down your bag and sit here.",
"example_zh": "把包包放下，坐這裡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "put down",
"kind": "base"
},
{
"form_key": "puts down",
"kind": "third"
},
{
"form_key": "putting down",
"kind": "ing"
},
{
"form_key": "put it down",
"kind": "separated_pronoun"
},
{
"form_key": "put them down",
"kind": "separated_pronoun"
},
{
"form_key": "puts it down",
"kind": "separated_pronoun"
},
{
"form_key": "puts them down",
"kind": "separated_pronoun"
},
{
"form_key": "putting it down",
"kind": "separated_pronoun"
},
{
"form_key": "putting them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "put on",
"phrase": "put on",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：put it on",
"sense_id": "put_on_1",
"meaning_zh": "穿上；戴上",
"example_en": "Put on your coat; it's cold outside.",
"example_zh": "穿上外套，外面很冷。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "put on",
"kind": "base"
},
{
"form_key": "puts on",
"kind": "third"
},
{
"form_key": "putting on",
"kind": "ing"
},
{
"form_key": "put it on",
"kind": "separated_pronoun"
},
{
"form_key": "put them on",
"kind": "separated_pronoun"
},
{
"form_key": "puts it on",
"kind": "separated_pronoun"
},
{
"form_key": "puts them on",
"kind": "separated_pronoun"
},
{
"form_key": "putting it on",
"kind": "separated_pronoun"
},
{
"form_key": "putting them on",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "put out",
"phrase": "put out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：put it out",
"sense_id": "put_out_1",
"meaning_zh": "撲滅",
"example_en": "Firefighters put out the fire quickly.",
"example_zh": "消防員很快就把火撲滅了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "put out",
"kind": "base"
},
{
"form_key": "puts out",
"kind": "third"
},
{
"form_key": "putting out",
"kind": "ing"
},
{
"form_key": "put it out",
"kind": "separated_pronoun"
},
{
"form_key": "put them out",
"kind": "separated_pronoun"
},
{
"form_key": "puts it out",
"kind": "separated_pronoun"
},
{
"form_key": "puts them out",
"kind": "separated_pronoun"
},
{
"form_key": "putting it out",
"kind": "separated_pronoun"
},
{
"form_key": "putting them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "put together",
"phrase": "put together",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：put it together",
"sense_id": "put_together_1",
"meaning_zh": "組裝；彙整",
"example_en": "He put together the desk by himself.",
"example_zh": "他自己把書桌組好了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "particle",
"text": "together"
}
],
"forms": [
{
"form_key": "put together",
"kind": "base"
},
{
"form_key": "puts together",
"kind": "third"
},
{
"form_key": "putting together",
"kind": "ing"
},
{
"form_key": "put it together",
"kind": "separated_pronoun"
},
{
"form_key": "put them together",
"kind": "separated_pronoun"
},
{
"form_key": "puts it together",
"kind": "separated_pronoun"
},
{
"form_key": "puts them together",
"kind": "separated_pronoun"
},
{
"form_key": "putting it together",
"kind": "separated_pronoun"
},
{
"form_key": "putting them together",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "ring up",
"phrase": "ring up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：ring it up",
"sense_id": "ring_up_1",
"meaning_zh": "打電話給",
"example_en": "I will ring up the restaurant to book a table.",
"example_zh": "我會打電話給餐廳訂位。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "ring"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "ring up",
"kind": "base"
},
{
"form_key": "rings up",
"kind": "third"
},
{
"form_key": "ringing up",
"kind": "ing"
},
{
"form_key": "rang up",
"kind": "past"
},
{
"form_key": "rung up",
"kind": "past"
},
{
"form_key": "ring it up",
"kind": "separated_pronoun"
},
{
"form_key": "ring them up",
"kind": "separated_pronoun"
},
{
"form_key": "rings it up",
"kind": "separated_pronoun"
},
{
"form_key": "rings them up",
"kind": "separated_pronoun"
},
{
"form_key": "ringing it up",
"kind": "separated_pronoun"
},
{
"form_key": "ringing them up",
"kind": "separated_pronoun"
},
{
"form_key": "rang it up",
"kind": "separated_pronoun"
},
{
"form_key": "rang them up",
"kind": "separated_pronoun"
},
{
"form_key": "rung it up",
"kind": "separated_pronoun"
},
{
"form_key": "rung them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "rule out",
"phrase": "rule out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：rule it out",
"sense_id": "rule_out_1",
"meaning_zh": "排除",
"example_en": "The doctor ruled out cancer.",
"example_zh": "醫生排除了癌症的可能。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "rule"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "rule out",
"kind": "base"
},
{
"form_key": "rules out",
"kind": "third"
},
{
"form_key": "ruling out",
"kind": "ing"
},
{
"form_key": "ruled out",
"kind": "past"
},
{
"form_key": "rule it out",
"kind": "separated_pronoun"
},
{
"form_key": "rule them out",
"kind": "separated_pronoun"
},
{
"form_key": "rules it out",
"kind": "separated_pronoun"
},
{
"form_key": "rules them out",
"kind": "separated_pronoun"
},
{
"form_key": "ruling it out",
"kind": "separated_pronoun"
},
{
"form_key": "ruling them out",
"kind": "separated_pronoun"
},
{
"form_key": "ruled it out",
"kind": "separated_pronoun"
},
{
"form_key": "ruled them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "set aside",
"phrase": "set aside",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：set it aside",
"sense_id": "set_aside_1",
"meaning_zh": "留出；擱置",
"example_en": "Try to set aside some time to read.",
"example_zh": "試著留點時間閱讀。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "set"
},
{
"seq": 2,
"role": "particle",
"text": "aside"
}
],
"forms": [
{
"form_key": "set aside",
"kind": "base"
},
{
"form_key": "sets aside",
"kind": "third"
},
{
"form_key": "setting aside",
"kind": "ing"
},
{
"form_key": "set it aside",
"kind": "separated_pronoun"
},
{
"form_key": "set them aside",
"kind": "separated_pronoun"
},
{
"form_key": "sets it aside",
"kind": "separated_pronoun"
},
{
"form_key": "sets them aside",
"kind": "separated_pronoun"
},
{
"form_key": "setting it aside",
"kind": "separated_pronoun"
},
{
"form_key": "setting them aside",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "show off",
"phrase": "show off",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：show it off",
"sense_id": "show_off_1",
"meaning_zh": "炫耀",
"example_en": "He likes to show off his new phone.",
"example_zh": "他喜歡炫耀他的新手機。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "show"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "show off",
"kind": "base"
},
{
"form_key": "shows off",
"kind": "third"
},
{
"form_key": "showing off",
"kind": "ing"
},
{
"form_key": "showed off",
"kind": "past"
},
{
"form_key": "shown off",
"kind": "past"
},
{
"form_key": "show it off",
"kind": "separated_pronoun"
},
{
"form_key": "show them off",
"kind": "separated_pronoun"
},
{
"form_key": "shows it off",
"kind": "separated_pronoun"
},
{
"form_key": "shows them off",
"kind": "separated_pronoun"
},
{
"form_key": "showing it off",
"kind": "separated_pronoun"
},
{
"form_key": "showing them off",
"kind": "separated_pronoun"
},
{
"form_key": "showed it off",
"kind": "separated_pronoun"
},
{
"form_key": "showed them off",
"kind": "separated_pronoun"
},
{
"form_key": "shown it off",
"kind": "separated_pronoun"
},
{
"form_key": "shown them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "shut down",
"phrase": "shut down",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：shut it down",
"sense_id": "shut_down_1",
"meaning_zh": "關閉",
"example_en": "The factory was forced to shut down last year.",
"example_zh": "那間工廠去年被迫關閉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "shut"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "shut down",
"kind": "base"
},
{
"form_key": "shuts down",
"kind": "third"
},
{
"form_key": "shutting down",
"kind": "ing"
},
{
"form_key": "shut it down",
"kind": "separated_pronoun"
},
{
"form_key": "shut them down",
"kind": "separated_pronoun"
},
{
"form_key": "shuts it down",
"kind": "separated_pronoun"
},
{
"form_key": "shuts them down",
"kind": "separated_pronoun"
},
{
"form_key": "shutting it down",
"kind": "separated_pronoun"
},
{
"form_key": "shutting them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "sort out",
"phrase": "sort out",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：sort it out",
"sense_id": "sort_out_1",
"meaning_zh": "整理；解決",
"example_en": "We need to sort out this problem today.",
"example_zh": "我們今天得解決這個問題。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "sort"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "sort out",
"kind": "base"
},
{
"form_key": "sorts out",
"kind": "third"
},
{
"form_key": "sorting out",
"kind": "ing"
},
{
"form_key": "sorted out",
"kind": "past"
},
{
"form_key": "sort it out",
"kind": "separated_pronoun"
},
{
"form_key": "sort them out",
"kind": "separated_pronoun"
},
{
"form_key": "sorts it out",
"kind": "separated_pronoun"
},
{
"form_key": "sorts them out",
"kind": "separated_pronoun"
},
{
"form_key": "sorting it out",
"kind": "separated_pronoun"
},
{
"form_key": "sorting them out",
"kind": "separated_pronoun"
},
{
"form_key": "sorted it out",
"kind": "separated_pronoun"
},
{
"form_key": "sorted them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "take apart",
"phrase": "take apart",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：take it apart",
"sense_id": "take_apart_1",
"meaning_zh": "拆開",
"example_en": "The boy loves to take apart old radios.",
"example_zh": "那男孩很愛拆舊收音機。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "particle",
"text": "apart"
}
],
"forms": [
{
"form_key": "take apart",
"kind": "base"
},
{
"form_key": "takes apart",
"kind": "third"
},
{
"form_key": "taking apart",
"kind": "ing"
},
{
"form_key": "took apart",
"kind": "past"
},
{
"form_key": "taken apart",
"kind": "past"
},
{
"form_key": "take it apart",
"kind": "separated_pronoun"
},
{
"form_key": "take them apart",
"kind": "separated_pronoun"
},
{
"form_key": "takes it apart",
"kind": "separated_pronoun"
},
{
"form_key": "takes them apart",
"kind": "separated_pronoun"
},
{
"form_key": "taking it apart",
"kind": "separated_pronoun"
},
{
"form_key": "taking them apart",
"kind": "separated_pronoun"
},
{
"form_key": "took it apart",
"kind": "separated_pronoun"
},
{
"form_key": "took them apart",
"kind": "separated_pronoun"
},
{
"form_key": "taken it apart",
"kind": "separated_pronoun"
},
{
"form_key": "taken them apart",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "take back",
"phrase": "take back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：take it back",
"sense_id": "take_back_1",
"meaning_zh": "收回；退回",
"example_en": "I take back what I said.",
"example_zh": "我收回我說的話。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "take back",
"kind": "base"
},
{
"form_key": "takes back",
"kind": "third"
},
{
"form_key": "taking back",
"kind": "ing"
},
{
"form_key": "took back",
"kind": "past"
},
{
"form_key": "taken back",
"kind": "past"
},
{
"form_key": "take it back",
"kind": "separated_pronoun"
},
{
"form_key": "take them back",
"kind": "separated_pronoun"
},
{
"form_key": "takes it back",
"kind": "separated_pronoun"
},
{
"form_key": "takes them back",
"kind": "separated_pronoun"
},
{
"form_key": "taking it back",
"kind": "separated_pronoun"
},
{
"form_key": "taking them back",
"kind": "separated_pronoun"
},
{
"form_key": "took it back",
"kind": "separated_pronoun"
},
{
"form_key": "took them back",
"kind": "separated_pronoun"
},
{
"form_key": "taken it back",
"kind": "separated_pronoun"
},
{
"form_key": "taken them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "take down",
"phrase": "take down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：take it down",
"sense_id": "take_down_1",
"meaning_zh": "記下；拆下",
"example_en": "The students took down the posters.",
"example_zh": "學生把海報拆下來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "take down",
"kind": "base"
},
{
"form_key": "takes down",
"kind": "third"
},
{
"form_key": "taking down",
"kind": "ing"
},
{
"form_key": "took down",
"kind": "past"
},
{
"form_key": "taken down",
"kind": "past"
},
{
"form_key": "take it down",
"kind": "separated_pronoun"
},
{
"form_key": "take them down",
"kind": "separated_pronoun"
},
{
"form_key": "takes it down",
"kind": "separated_pronoun"
},
{
"form_key": "takes them down",
"kind": "separated_pronoun"
},
{
"form_key": "taking it down",
"kind": "separated_pronoun"
},
{
"form_key": "taking them down",
"kind": "separated_pronoun"
},
{
"form_key": "took it down",
"kind": "separated_pronoun"
},
{
"form_key": "took them down",
"kind": "separated_pronoun"
},
{
"form_key": "taken it down",
"kind": "separated_pronoun"
},
{
"form_key": "taken them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "take in",
"phrase": "take in",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：take it in",
"sense_id": "take_in_1",
"meaning_zh": "吸收；理解",
"example_en": "It was too much information to take in at once.",
"example_zh": "資訊太多，一次吸收不了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "take in",
"kind": "base"
},
{
"form_key": "takes in",
"kind": "third"
},
{
"form_key": "taking in",
"kind": "ing"
},
{
"form_key": "took in",
"kind": "past"
},
{
"form_key": "taken in",
"kind": "past"
},
{
"form_key": "take it in",
"kind": "separated_pronoun"
},
{
"form_key": "take them in",
"kind": "separated_pronoun"
},
{
"form_key": "takes it in",
"kind": "separated_pronoun"
},
{
"form_key": "takes them in",
"kind": "separated_pronoun"
},
{
"form_key": "taking it in",
"kind": "separated_pronoun"
},
{
"form_key": "taking them in",
"kind": "separated_pronoun"
},
{
"form_key": "took it in",
"kind": "separated_pronoun"
},
{
"form_key": "took them in",
"kind": "separated_pronoun"
},
{
"form_key": "taken it in",
"kind": "separated_pronoun"
},
{
"form_key": "taken them in",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "talk over",
"phrase": "talk over",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：talk it over",
"sense_id": "talk_over_1",
"meaning_zh": "商量",
"example_en": "Let's talk over the plan tonight.",
"example_zh": "我們今晚商量一下這個計畫。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "talk"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "talk over",
"kind": "base"
},
{
"form_key": "talks over",
"kind": "third"
},
{
"form_key": "talking over",
"kind": "ing"
},
{
"form_key": "talked over",
"kind": "past"
},
{
"form_key": "talk it over",
"kind": "separated_pronoun"
},
{
"form_key": "talk them over",
"kind": "separated_pronoun"
},
{
"form_key": "talks it over",
"kind": "separated_pronoun"
},
{
"form_key": "talks them over",
"kind": "separated_pronoun"
},
{
"form_key": "talking it over",
"kind": "separated_pronoun"
},
{
"form_key": "talking them over",
"kind": "separated_pronoun"
},
{
"form_key": "talked it over",
"kind": "separated_pronoun"
},
{
"form_key": "talked them over",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "tear down",
"phrase": "tear down",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：tear it down",
"sense_id": "tear_down_1",
"meaning_zh": "拆毀",
"example_en": "They will tear down the old building.",
"example_zh": "他們將拆掉那棟舊大樓。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tear"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "tear down",
"kind": "base"
},
{
"form_key": "tears down",
"kind": "third"
},
{
"form_key": "tearing down",
"kind": "ing"
},
{
"form_key": "tore down",
"kind": "past"
},
{
"form_key": "torn down",
"kind": "past"
},
{
"form_key": "tear it down",
"kind": "separated_pronoun"
},
{
"form_key": "tear them down",
"kind": "separated_pronoun"
},
{
"form_key": "tears it down",
"kind": "separated_pronoun"
},
{
"form_key": "tears them down",
"kind": "separated_pronoun"
},
{
"form_key": "tearing it down",
"kind": "separated_pronoun"
},
{
"form_key": "tearing them down",
"kind": "separated_pronoun"
},
{
"form_key": "tore it down",
"kind": "separated_pronoun"
},
{
"form_key": "tore them down",
"kind": "separated_pronoun"
},
{
"form_key": "torn it down",
"kind": "separated_pronoun"
},
{
"form_key": "torn them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "tear up",
"phrase": "tear up",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：tear it up",
"sense_id": "tear_up_1",
"meaning_zh": "撕碎",
"example_en": "She tore up the letter.",
"example_zh": "她把那封信撕碎了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tear"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "tear up",
"kind": "base"
},
{
"form_key": "tears up",
"kind": "third"
},
{
"form_key": "tearing up",
"kind": "ing"
},
{
"form_key": "tore up",
"kind": "past"
},
{
"form_key": "torn up",
"kind": "past"
},
{
"form_key": "tear it up",
"kind": "separated_pronoun"
},
{
"form_key": "tear them up",
"kind": "separated_pronoun"
},
{
"form_key": "tears it up",
"kind": "separated_pronoun"
},
{
"form_key": "tears them up",
"kind": "separated_pronoun"
},
{
"form_key": "tearing it up",
"kind": "separated_pronoun"
},
{
"form_key": "tearing them up",
"kind": "separated_pronoun"
},
{
"form_key": "tore it up",
"kind": "separated_pronoun"
},
{
"form_key": "tore them up",
"kind": "separated_pronoun"
},
{
"form_key": "torn it up",
"kind": "separated_pronoun"
},
{
"form_key": "torn them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "think over",
"phrase": "think over",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：think it over",
"sense_id": "think_over_1",
"meaning_zh": "仔細考慮",
"example_en": "Take a day to think over the offer.",
"example_zh": "花一天仔細考慮這個提議。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "think"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "think over",
"kind": "base"
},
{
"form_key": "thinks over",
"kind": "third"
},
{
"form_key": "thinking over",
"kind": "ing"
},
{
"form_key": "thought over",
"kind": "past"
},
{
"form_key": "think it over",
"kind": "separated_pronoun"
},
{
"form_key": "think them over",
"kind": "separated_pronoun"
},
{
"form_key": "thinks it over",
"kind": "separated_pronoun"
},
{
"form_key": "thinks them over",
"kind": "separated_pronoun"
},
{
"form_key": "thinking it over",
"kind": "separated_pronoun"
},
{
"form_key": "thinking them over",
"kind": "separated_pronoun"
},
{
"form_key": "thought it over",
"kind": "separated_pronoun"
},
{
"form_key": "thought them over",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "throw away",
"phrase": "throw away",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：throw it away",
"sense_id": "throw_away_1",
"meaning_zh": "丟掉",
"example_en": "Don't throw away the receipt.",
"example_zh": "別把收據丟掉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "throw"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "throw away",
"kind": "base"
},
{
"form_key": "throws away",
"kind": "third"
},
{
"form_key": "throwing away",
"kind": "ing"
},
{
"form_key": "threw away",
"kind": "past"
},
{
"form_key": "thrown away",
"kind": "past"
},
{
"form_key": "throw it away",
"kind": "separated_pronoun"
},
{
"form_key": "throw them away",
"kind": "separated_pronoun"
},
{
"form_key": "throws it away",
"kind": "separated_pronoun"
},
{
"form_key": "throws them away",
"kind": "separated_pronoun"
},
{
"form_key": "throwing it away",
"kind": "separated_pronoun"
},
{
"form_key": "throwing them away",
"kind": "separated_pronoun"
},
{
"form_key": "threw it away",
"kind": "separated_pronoun"
},
{
"form_key": "threw them away",
"kind": "separated_pronoun"
},
{
"form_key": "thrown it away",
"kind": "separated_pronoun"
},
{
"form_key": "thrown them away",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "try on",
"phrase": "try on",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：try it on",
"sense_id": "try_on_1",
"meaning_zh": "試穿",
"example_en": "Can I try on these shoes?",
"example_zh": "我可以試穿這雙鞋嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "try"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "try on",
"kind": "base"
},
{
"form_key": "tries on",
"kind": "third"
},
{
"form_key": "trying on",
"kind": "ing"
},
{
"form_key": "tried on",
"kind": "past"
},
{
"form_key": "try it on",
"kind": "separated_pronoun"
},
{
"form_key": "try them on",
"kind": "separated_pronoun"
},
{
"form_key": "tries it on",
"kind": "separated_pronoun"
},
{
"form_key": "tries them on",
"kind": "separated_pronoun"
},
{
"form_key": "trying it on",
"kind": "separated_pronoun"
},
{
"form_key": "trying them on",
"kind": "separated_pronoun"
},
{
"form_key": "tried it on",
"kind": "separated_pronoun"
},
{
"form_key": "tried them on",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "try out",
"phrase": "try out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：try it out",
"sense_id": "try_out_1",
"meaning_zh": "試用",
"example_en": "I want to try out the new camera.",
"example_zh": "我想試用那台新相機。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "try"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "try out",
"kind": "base"
},
{
"form_key": "tries out",
"kind": "third"
},
{
"form_key": "trying out",
"kind": "ing"
},
{
"form_key": "tried out",
"kind": "past"
},
{
"form_key": "try it out",
"kind": "separated_pronoun"
},
{
"form_key": "try them out",
"kind": "separated_pronoun"
},
{
"form_key": "tries it out",
"kind": "separated_pronoun"
},
{
"form_key": "tries them out",
"kind": "separated_pronoun"
},
{
"form_key": "trying it out",
"kind": "separated_pronoun"
},
{
"form_key": "trying them out",
"kind": "separated_pronoun"
},
{
"form_key": "tried it out",
"kind": "separated_pronoun"
},
{
"form_key": "tried them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "turn down",
"phrase": "turn down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：turn it down",
"sense_id": "turn_down_1",
"meaning_zh": "拒絕；調小",
"example_en": "She turned down the job.",
"example_zh": "她拒絕了那份工作。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "turn"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "turn down",
"kind": "base"
},
{
"form_key": "turns down",
"kind": "third"
},
{
"form_key": "turning down",
"kind": "ing"
},
{
"form_key": "turned down",
"kind": "past"
},
{
"form_key": "turn it down",
"kind": "separated_pronoun"
},
{
"form_key": "turn them down",
"kind": "separated_pronoun"
},
{
"form_key": "turns it down",
"kind": "separated_pronoun"
},
{
"form_key": "turns them down",
"kind": "separated_pronoun"
},
{
"form_key": "turning it down",
"kind": "separated_pronoun"
},
{
"form_key": "turning them down",
"kind": "separated_pronoun"
},
{
"form_key": "turned it down",
"kind": "separated_pronoun"
},
{
"form_key": "turned them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "turn in",
"phrase": "turn in",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：turn it in",
"sense_id": "turn_in_1",
"meaning_zh": "繳交",
"example_en": "Please turn in your report by Monday.",
"example_zh": "請在星期一前繳交報告。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "turn"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "turn in",
"kind": "base"
},
{
"form_key": "turns in",
"kind": "third"
},
{
"form_key": "turning in",
"kind": "ing"
},
{
"form_key": "turned in",
"kind": "past"
},
{
"form_key": "turn it in",
"kind": "separated_pronoun"
},
{
"form_key": "turn them in",
"kind": "separated_pronoun"
},
{
"form_key": "turns it in",
"kind": "separated_pronoun"
},
{
"form_key": "turns them in",
"kind": "separated_pronoun"
},
{
"form_key": "turning it in",
"kind": "separated_pronoun"
},
{
"form_key": "turning them in",
"kind": "separated_pronoun"
},
{
"form_key": "turned it in",
"kind": "separated_pronoun"
},
{
"form_key": "turned them in",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "use up",
"phrase": "use up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：use it up",
"sense_id": "use_up_1",
"meaning_zh": "用完",
"example_en": "We used up all the milk.",
"example_zh": "我們把牛奶全用完了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "use"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "use up",
"kind": "base"
},
{
"form_key": "uses up",
"kind": "third"
},
{
"form_key": "using up",
"kind": "ing"
},
{
"form_key": "used up",
"kind": "past"
},
{
"form_key": "use it up",
"kind": "separated_pronoun"
},
{
"form_key": "use them up",
"kind": "separated_pronoun"
},
{
"form_key": "uses it up",
"kind": "separated_pronoun"
},
{
"form_key": "uses them up",
"kind": "separated_pronoun"
},
{
"form_key": "using it up",
"kind": "separated_pronoun"
},
{
"form_key": "using them up",
"kind": "separated_pronoun"
},
{
"form_key": "used it up",
"kind": "separated_pronoun"
},
{
"form_key": "used them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "wear out",
"phrase": "wear out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：wear it out",
"sense_id": "wear_out_1",
"meaning_zh": "穿破；使疲憊",
"example_en": "Running every day will wear out your shoes.",
"example_zh": "每天跑步會把鞋子穿壞。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wear"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "wear out",
"kind": "base"
},
{
"form_key": "wears out",
"kind": "third"
},
{
"form_key": "wearing out",
"kind": "ing"
},
{
"form_key": "wore out",
"kind": "past"
},
{
"form_key": "worn out",
"kind": "past"
},
{
"form_key": "wear it out",
"kind": "separated_pronoun"
},
{
"form_key": "wear them out",
"kind": "separated_pronoun"
},
{
"form_key": "wears it out",
"kind": "separated_pronoun"
},
{
"form_key": "wears them out",
"kind": "separated_pronoun"
},
{
"form_key": "wearing it out",
"kind": "separated_pronoun"
},
{
"form_key": "wearing them out",
"kind": "separated_pronoun"
},
{
"form_key": "wore it out",
"kind": "separated_pronoun"
},
{
"form_key": "wore them out",
"kind": "separated_pronoun"
},
{
"form_key": "worn it out",
"kind": "separated_pronoun"
},
{
"form_key": "worn them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "wipe out",
"phrase": "wipe out",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：wipe it out",
"sense_id": "wipe_out_1",
"meaning_zh": "消滅",
"example_en": "The flood wiped out the whole village.",
"example_zh": "洪水摧毀了整個村莊。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wipe"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "wipe out",
"kind": "base"
},
{
"form_key": "wipes out",
"kind": "third"
},
{
"form_key": "wiping out",
"kind": "ing"
},
{
"form_key": "wiped out",
"kind": "past"
},
{
"form_key": "wipe it out",
"kind": "separated_pronoun"
},
{
"form_key": "wipe them out",
"kind": "separated_pronoun"
},
{
"form_key": "wipes it out",
"kind": "separated_pronoun"
},
{
"form_key": "wipes them out",
"kind": "separated_pronoun"
},
{
"form_key": "wiping it out",
"kind": "separated_pronoun"
},
{
"form_key": "wiping them out",
"kind": "separated_pronoun"
},
{
"form_key": "wiped it out",
"kind": "separated_pronoun"
},
{
"form_key": "wiped them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "work out",
"phrase": "work out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：work it out",
"sense_id": "work_out_1",
"meaning_zh": "想出；運動",
"example_en": "We will work out a solution.",
"example_zh": "我們會想出解決辦法。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "work"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "work out",
"kind": "base"
},
{
"form_key": "works out",
"kind": "third"
},
{
"form_key": "working out",
"kind": "ing"
},
{
"form_key": "worked out",
"kind": "past"
},
{
"form_key": "work it out",
"kind": "separated_pronoun"
},
{
"form_key": "work them out",
"kind": "separated_pronoun"
},
{
"form_key": "works it out",
"kind": "separated_pronoun"
},
{
"form_key": "works them out",
"kind": "separated_pronoun"
},
{
"form_key": "working it out",
"kind": "separated_pronoun"
},
{
"form_key": "working them out",
"kind": "separated_pronoun"
},
{
"form_key": "worked it out",
"kind": "separated_pronoun"
},
{
"form_key": "worked them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "write down",
"phrase": "write down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：write it down",
"sense_id": "write_down_1",
"meaning_zh": "寫下",
"example_en": "Write down your name here.",
"example_zh": "把你的名字寫在這裡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "write"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "write down",
"kind": "base"
},
{
"form_key": "writes down",
"kind": "third"
},
{
"form_key": "writing down",
"kind": "ing"
},
{
"form_key": "writed down",
"kind": "past"
},
{
"form_key": "write it down",
"kind": "separated_pronoun"
},
{
"form_key": "write them down",
"kind": "separated_pronoun"
},
{
"form_key": "writes it down",
"kind": "separated_pronoun"
},
{
"form_key": "writes them down",
"kind": "separated_pronoun"
},
{
"form_key": "writing it down",
"kind": "separated_pronoun"
},
{
"form_key": "writing them down",
"kind": "separated_pronoun"
},
{
"form_key": "writed it down",
"kind": "separated_pronoun"
},
{
"form_key": "writed them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "back up",
"phrase": "back up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：back it up",
"sense_id": "back_up_1",
"meaning_zh": "備份；支持",
"example_en": "You should back up your files.",
"example_zh": "你應該備份你的檔案。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "back"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "back up",
"kind": "base"
},
{
"form_key": "backs up",
"kind": "third"
},
{
"form_key": "backing up",
"kind": "ing"
},
{
"form_key": "backed up",
"kind": "past"
},
{
"form_key": "back it up",
"kind": "separated_pronoun"
},
{
"form_key": "back them up",
"kind": "separated_pronoun"
},
{
"form_key": "backs it up",
"kind": "separated_pronoun"
},
{
"form_key": "backs them up",
"kind": "separated_pronoun"
},
{
"form_key": "backing it up",
"kind": "separated_pronoun"
},
{
"form_key": "backing them up",
"kind": "separated_pronoun"
},
{
"form_key": "backed it up",
"kind": "separated_pronoun"
},
{
"form_key": "backed them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "block out",
"phrase": "block out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：block it out",
"sense_id": "block_out_1",
"meaning_zh": "擋住",
"example_en": "The curtains block out the sunlight.",
"example_zh": "窗簾把陽光擋住了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "block"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "block out",
"kind": "base"
},
{
"form_key": "blocks out",
"kind": "third"
},
{
"form_key": "blocking out",
"kind": "ing"
},
{
"form_key": "blocked out",
"kind": "past"
},
{
"form_key": "block it out",
"kind": "separated_pronoun"
},
{
"form_key": "block them out",
"kind": "separated_pronoun"
},
{
"form_key": "blocks it out",
"kind": "separated_pronoun"
},
{
"form_key": "blocks them out",
"kind": "separated_pronoun"
},
{
"form_key": "blocking it out",
"kind": "separated_pronoun"
},
{
"form_key": "blocking them out",
"kind": "separated_pronoun"
},
{
"form_key": "blocked it out",
"kind": "separated_pronoun"
},
{
"form_key": "blocked them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "blow up",
"phrase": "blow up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：blow it up",
"sense_id": "blow_up_1",
"meaning_zh": "炸毀；吹氣",
"example_en": "Help me blow up these balloons.",
"example_zh": "幫我把這些氣球吹起來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "blow"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "blow up",
"kind": "base"
},
{
"form_key": "blows up",
"kind": "third"
},
{
"form_key": "blowing up",
"kind": "ing"
},
{
"form_key": "blew up",
"kind": "past"
},
{
"form_key": "blown up",
"kind": "past"
},
{
"form_key": "blow it up",
"kind": "separated_pronoun"
},
{
"form_key": "blow them up",
"kind": "separated_pronoun"
},
{
"form_key": "blows it up",
"kind": "separated_pronoun"
},
{
"form_key": "blows them up",
"kind": "separated_pronoun"
},
{
"form_key": "blowing it up",
"kind": "separated_pronoun"
},
{
"form_key": "blowing them up",
"kind": "separated_pronoun"
},
{
"form_key": "blew it up",
"kind": "separated_pronoun"
},
{
"form_key": "blew them up",
"kind": "separated_pronoun"
},
{
"form_key": "blown it up",
"kind": "separated_pronoun"
},
{
"form_key": "blown them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "bring back",
"phrase": "bring back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：bring it back",
"sense_id": "bring_back_1",
"meaning_zh": "帶回；使想起",
"example_en": "This song brings back memories.",
"example_zh": "這首歌勾起了回憶。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "bring"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "bring back",
"kind": "base"
},
{
"form_key": "brings back",
"kind": "third"
},
{
"form_key": "bringing back",
"kind": "ing"
},
{
"form_key": "brought back",
"kind": "past"
},
{
"form_key": "bring it back",
"kind": "separated_pronoun"
},
{
"form_key": "bring them back",
"kind": "separated_pronoun"
},
{
"form_key": "brings it back",
"kind": "separated_pronoun"
},
{
"form_key": "brings them back",
"kind": "separated_pronoun"
},
{
"form_key": "bringing it back",
"kind": "separated_pronoun"
},
{
"form_key": "bringing them back",
"kind": "separated_pronoun"
},
{
"form_key": "brought it back",
"kind": "separated_pronoun"
},
{
"form_key": "brought them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "burn down",
"phrase": "burn down",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：burn it down",
"sense_id": "burn_down_1",
"meaning_zh": "燒毀",
"example_en": "The fire burned down the barn.",
"example_zh": "那場火把穀倉燒毀了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "burn"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "burn down",
"kind": "base"
},
{
"form_key": "burns down",
"kind": "third"
},
{
"form_key": "burning down",
"kind": "ing"
},
{
"form_key": "burned down",
"kind": "past"
},
{
"form_key": "burnt down",
"kind": "past"
},
{
"form_key": "burn it down",
"kind": "separated_pronoun"
},
{
"form_key": "burn them down",
"kind": "separated_pronoun"
},
{
"form_key": "burns it down",
"kind": "separated_pronoun"
},
{
"form_key": "burns them down",
"kind": "separated_pronoun"
},
{
"form_key": "burning it down",
"kind": "separated_pronoun"
},
{
"form_key": "burning them down",
"kind": "separated_pronoun"
},
{
"form_key": "burned it down",
"kind": "separated_pronoun"
},
{
"form_key": "burned them down",
"kind": "separated_pronoun"
},
{
"form_key": "burnt it down",
"kind": "separated_pronoun"
},
{
"form_key": "burnt them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "call back",
"phrase": "call back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：call it back",
"sense_id": "call_back_1",
"meaning_zh": "回電",
"example_en": "I will call back after class.",
"example_zh": "我下課後回電。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "call"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "call back",
"kind": "base"
},
{
"form_key": "calls back",
"kind": "third"
},
{
"form_key": "calling back",
"kind": "ing"
},
{
"form_key": "called back",
"kind": "past"
},
{
"form_key": "call it back",
"kind": "separated_pronoun"
},
{
"form_key": "call them back",
"kind": "separated_pronoun"
},
{
"form_key": "calls it back",
"kind": "separated_pronoun"
},
{
"form_key": "calls them back",
"kind": "separated_pronoun"
},
{
"form_key": "calling it back",
"kind": "separated_pronoun"
},
{
"form_key": "calling them back",
"kind": "separated_pronoun"
},
{
"form_key": "called it back",
"kind": "separated_pronoun"
},
{
"form_key": "called them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "cross out",
"phrase": "cross out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：cross it out",
"sense_id": "cross_out_1",
"meaning_zh": "劃掉",
"example_en": "Cross out the wrong answer.",
"example_zh": "把錯的答案劃掉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "cross"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "cross out",
"kind": "base"
},
{
"form_key": "crosses out",
"kind": "third"
},
{
"form_key": "crossing out",
"kind": "ing"
},
{
"form_key": "crossed out",
"kind": "past"
},
{
"form_key": "cross it out",
"kind": "separated_pronoun"
},
{
"form_key": "cross them out",
"kind": "separated_pronoun"
},
{
"form_key": "crosses it out",
"kind": "separated_pronoun"
},
{
"form_key": "crosses them out",
"kind": "separated_pronoun"
},
{
"form_key": "crossing it out",
"kind": "separated_pronoun"
},
{
"form_key": "crossing them out",
"kind": "separated_pronoun"
},
{
"form_key": "crossed it out",
"kind": "separated_pronoun"
},
{
"form_key": "crossed them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "draw up",
"phrase": "draw up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：draw it up",
"sense_id": "draw_up_1",
"meaning_zh": "草擬",
"example_en": "The lawyer drew up a contract.",
"example_zh": "律師草擬了一份合約。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "draw"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "draw up",
"kind": "base"
},
{
"form_key": "draws up",
"kind": "third"
},
{
"form_key": "drawing up",
"kind": "ing"
},
{
"form_key": "drew up",
"kind": "past"
},
{
"form_key": "drawn up",
"kind": "past"
},
{
"form_key": "draw it up",
"kind": "separated_pronoun"
},
{
"form_key": "draw them up",
"kind": "separated_pronoun"
},
{
"form_key": "draws it up",
"kind": "separated_pronoun"
},
{
"form_key": "draws them up",
"kind": "separated_pronoun"
},
{
"form_key": "drawing it up",
"kind": "separated_pronoun"
},
{
"form_key": "drawing them up",
"kind": "separated_pronoun"
},
{
"form_key": "drew it up",
"kind": "separated_pronoun"
},
{
"form_key": "drew them up",
"kind": "separated_pronoun"
},
{
"form_key": "drawn it up",
"kind": "separated_pronoun"
},
{
"form_key": "drawn them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "drop off",
"phrase": "drop off",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：drop it off",
"sense_id": "drop_off_1",
"meaning_zh": "讓…下車；送交",
"example_en": "I will drop off the package on my way home.",
"example_zh": "我回家路上會把包裹送去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "drop"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "drop off",
"kind": "base"
},
{
"form_key": "drops off",
"kind": "third"
},
{
"form_key": "dropping off",
"kind": "ing"
},
{
"form_key": "dropped off",
"kind": "past"
},
{
"form_key": "drop it off",
"kind": "separated_pronoun"
},
{
"form_key": "drop them off",
"kind": "separated_pronoun"
},
{
"form_key": "drops it off",
"kind": "separated_pronoun"
},
{
"form_key": "drops them off",
"kind": "separated_pronoun"
},
{
"form_key": "dropping it off",
"kind": "separated_pronoun"
},
{
"form_key": "dropping them off",
"kind": "separated_pronoun"
},
{
"form_key": "dropped it off",
"kind": "separated_pronoun"
},
{
"form_key": "dropped them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "hang up",
"phrase": "hang up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：hang it up",
"sense_id": "hang_up_1",
"meaning_zh": "掛斷；掛起",
"example_en": "Don't hang up the phone yet.",
"example_zh": "先別掛電話。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hang"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "hang up",
"kind": "base"
},
{
"form_key": "hangs up",
"kind": "third"
},
{
"form_key": "hanging up",
"kind": "ing"
},
{
"form_key": "hung up",
"kind": "past"
},
{
"form_key": "hang it up",
"kind": "separated_pronoun"
},
{
"form_key": "hang them up",
"kind": "separated_pronoun"
},
{
"form_key": "hangs it up",
"kind": "separated_pronoun"
},
{
"form_key": "hangs them up",
"kind": "separated_pronoun"
},
{
"form_key": "hanging it up",
"kind": "separated_pronoun"
},
{
"form_key": "hanging them up",
"kind": "separated_pronoun"
},
{
"form_key": "hung it up",
"kind": "separated_pronoun"
},
{
"form_key": "hung them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "knock down",
"phrase": "knock down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：knock it down",
"sense_id": "knock_down_1",
"meaning_zh": "撞倒",
"example_en": "The truck knocked down a fence.",
"example_zh": "卡車撞倒了一道圍籬。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "knock"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "knock down",
"kind": "base"
},
{
"form_key": "knocks down",
"kind": "third"
},
{
"form_key": "knocking down",
"kind": "ing"
},
{
"form_key": "knocked down",
"kind": "past"
},
{
"form_key": "knock it down",
"kind": "separated_pronoun"
},
{
"form_key": "knock them down",
"kind": "separated_pronoun"
},
{
"form_key": "knocks it down",
"kind": "separated_pronoun"
},
{
"form_key": "knocks them down",
"kind": "separated_pronoun"
},
{
"form_key": "knocking it down",
"kind": "separated_pronoun"
},
{
"form_key": "knocking them down",
"kind": "separated_pronoun"
},
{
"form_key": "knocked it down",
"kind": "separated_pronoun"
},
{
"form_key": "knocked them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "knock out",
"phrase": "knock out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：knock it out",
"sense_id": "knock_out_1",
"meaning_zh": "擊昏；淘汰",
"example_en": "The boxer knocked out his opponent.",
"example_zh": "拳擊手把對手擊昏了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "knock"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "knock out",
"kind": "base"
},
{
"form_key": "knocks out",
"kind": "third"
},
{
"form_key": "knocking out",
"kind": "ing"
},
{
"form_key": "knocked out",
"kind": "past"
},
{
"form_key": "knock it out",
"kind": "separated_pronoun"
},
{
"form_key": "knock them out",
"kind": "separated_pronoun"
},
{
"form_key": "knocks it out",
"kind": "separated_pronoun"
},
{
"form_key": "knocks them out",
"kind": "separated_pronoun"
},
{
"form_key": "knocking it out",
"kind": "separated_pronoun"
},
{
"form_key": "knocking them out",
"kind": "separated_pronoun"
},
{
"form_key": "knocked it out",
"kind": "separated_pronoun"
},
{
"form_key": "knocked them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "lay off",
"phrase": "lay off",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：lay it off",
"sense_id": "lay_off_1",
"meaning_zh": "解僱",
"example_en": "The company laid off fifty workers.",
"example_zh": "公司解僱了五十名員工。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lay"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "lay off",
"kind": "base"
},
{
"form_key": "lays off",
"kind": "third"
},
{
"form_key": "laying off",
"kind": "ing"
},
{
"form_key": "laid off",
"kind": "past"
},
{
"form_key": "lay it off",
"kind": "separated_pronoun"
},
{
"form_key": "lay them off",
"kind": "separated_pronoun"
},
{
"form_key": "lays it off",
"kind": "separated_pronoun"
},
{
"form_key": "lays them off",
"kind": "separated_pronoun"
},
{
"form_key": "laying it off",
"kind": "separated_pronoun"
},
{
"form_key": "laying them off",
"kind": "separated_pronoun"
},
{
"form_key": "laid it off",
"kind": "separated_pronoun"
},
{
"form_key": "laid them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "leave behind",
"phrase": "leave behind",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：leave it behind",
"sense_id": "leave_behind_1",
"meaning_zh": "遺留",
"example_en": "Be careful not to leave behind your umbrella.",
"example_zh": "小心別忘了帶走雨傘。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "leave"
},
{
"seq": 2,
"role": "particle",
"text": "behind"
}
],
"forms": [
{
"form_key": "leave behind",
"kind": "base"
},
{
"form_key": "leaves behind",
"kind": "third"
},
{
"form_key": "leaving behind",
"kind": "ing"
},
{
"form_key": "left behind",
"kind": "past"
},
{
"form_key": "leave it behind",
"kind": "separated_pronoun"
},
{
"form_key": "leave them behind",
"kind": "separated_pronoun"
},
{
"form_key": "leaves it behind",
"kind": "separated_pronoun"
},
{
"form_key": "leaves them behind",
"kind": "separated_pronoun"
},
{
"form_key": "leaving it behind",
"kind": "separated_pronoun"
},
{
"form_key": "leaving them behind",
"kind": "separated_pronoun"
},
{
"form_key": "left it behind",
"kind": "separated_pronoun"
},
{
"form_key": "left them behind",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "light up",
"phrase": "light up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：light it up",
"sense_id": "light_up_1",
"meaning_zh": "點亮",
"example_en": "Candles light up the room.",
"example_zh": "蠟燭照亮了房間。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "light"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "light up",
"kind": "base"
},
{
"form_key": "lights up",
"kind": "third"
},
{
"form_key": "lighting up",
"kind": "ing"
},
{
"form_key": "lit up",
"kind": "past"
},
{
"form_key": "light it up",
"kind": "separated_pronoun"
},
{
"form_key": "light them up",
"kind": "separated_pronoun"
},
{
"form_key": "lights it up",
"kind": "separated_pronoun"
},
{
"form_key": "lights them up",
"kind": "separated_pronoun"
},
{
"form_key": "lighting it up",
"kind": "separated_pronoun"
},
{
"form_key": "lighting them up",
"kind": "separated_pronoun"
},
{
"form_key": "lit it up",
"kind": "separated_pronoun"
},
{
"form_key": "lit them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "lock up",
"phrase": "lock up",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：lock it up",
"sense_id": "lock_up_1",
"meaning_zh": "鎖上；監禁",
"example_en": "Remember to lock up the shop.",
"example_zh": "記得把店鎖好。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lock"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "lock up",
"kind": "base"
},
{
"form_key": "locks up",
"kind": "third"
},
{
"form_key": "locking up",
"kind": "ing"
},
{
"form_key": "locked up",
"kind": "past"
},
{
"form_key": "lock it up",
"kind": "separated_pronoun"
},
{
"form_key": "lock them up",
"kind": "separated_pronoun"
},
{
"form_key": "locks it up",
"kind": "separated_pronoun"
},
{
"form_key": "locks them up",
"kind": "separated_pronoun"
},
{
"form_key": "locking it up",
"kind": "separated_pronoun"
},
{
"form_key": "locking them up",
"kind": "separated_pronoun"
},
{
"form_key": "locked it up",
"kind": "separated_pronoun"
},
{
"form_key": "locked them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "look over",
"phrase": "look over",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：look it over",
"sense_id": "look_over_1",
"meaning_zh": "檢查",
"example_en": "Could you look over my essay?",
"example_zh": "你可以幫我看一下作文嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "look over",
"kind": "base"
},
{
"form_key": "looks over",
"kind": "third"
},
{
"form_key": "looking over",
"kind": "ing"
},
{
"form_key": "looked over",
"kind": "past"
},
{
"form_key": "look it over",
"kind": "separated_pronoun"
},
{
"form_key": "look them over",
"kind": "separated_pronoun"
},
{
"form_key": "looks it over",
"kind": "separated_pronoun"
},
{
"form_key": "looks them over",
"kind": "separated_pronoun"
},
{
"form_key": "looking it over",
"kind": "separated_pronoun"
},
{
"form_key": "looking them over",
"kind": "separated_pronoun"
},
{
"form_key": "looked it over",
"kind": "separated_pronoun"
},
{
"form_key": "looked them over",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "mix up",
"phrase": "mix up",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：mix it up",
"sense_id": "mix_up_1",
"meaning_zh": "搞混",
"example_en": "People often mix up the twins.",
"example_zh": "大家常把那對雙胞胎搞混。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "mix"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "mix up",
"kind": "base"
},
{
"form_key": "mixes up",
"kind": "third"
},
{
"form_key": "mixing up",
"kind": "ing"
},
{
"form_key": "mixed up",
"kind": "past"
},
{
"form_key": "mix it up",
"kind": "separated_pronoun"
},
{
"form_key": "mix them up",
"kind": "separated_pronoun"
},
{
"form_key": "mixes it up",
"kind": "separated_pronoun"
},
{
"form_key": "mixes them up",
"kind": "separated_pronoun"
},
{
"form_key": "mixing it up",
"kind": "separated_pronoun"
},
{
"form_key": "mixing them up",
"kind": "separated_pronoun"
},
{
"form_key": "mixed it up",
"kind": "separated_pronoun"
},
{
"form_key": "mixed them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "note down",
"phrase": "note down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：note it down",
"sense_id": "note_down_1",
"meaning_zh": "記下",
"example_en": "I noted down his phone number.",
"example_zh": "我把他的電話記下來了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "note"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "note down",
"kind": "base"
},
{
"form_key": "notes down",
"kind": "third"
},
{
"form_key": "noting down",
"kind": "ing"
},
{
"form_key": "noted down",
"kind": "past"
},
{
"form_key": "note it down",
"kind": "separated_pronoun"
},
{
"form_key": "note them down",
"kind": "separated_pronoun"
},
{
"form_key": "notes it down",
"kind": "separated_pronoun"
},
{
"form_key": "notes them down",
"kind": "separated_pronoun"
},
{
"form_key": "noting it down",
"kind": "separated_pronoun"
},
{
"form_key": "noting them down",
"kind": "separated_pronoun"
},
{
"form_key": "noted it down",
"kind": "separated_pronoun"
},
{
"form_key": "noted them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "pile up",
"phrase": "pile up",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：pile it up",
"sense_id": "pile_up_1",
"meaning_zh": "堆積",
"example_en": "The dishes began to pile up in the sink.",
"example_zh": "碗盤開始在水槽裡堆積。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pile"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "pile up",
"kind": "base"
},
{
"form_key": "piles up",
"kind": "third"
},
{
"form_key": "piling up",
"kind": "ing"
},
{
"form_key": "piled up",
"kind": "past"
},
{
"form_key": "pile it up",
"kind": "separated_pronoun"
},
{
"form_key": "pile them up",
"kind": "separated_pronoun"
},
{
"form_key": "piles it up",
"kind": "separated_pronoun"
},
{
"form_key": "piles them up",
"kind": "separated_pronoun"
},
{
"form_key": "piling it up",
"kind": "separated_pronoun"
},
{
"form_key": "piling them up",
"kind": "separated_pronoun"
},
{
"form_key": "piled it up",
"kind": "separated_pronoun"
},
{
"form_key": "piled them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "print out",
"phrase": "print out",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：print it out",
"sense_id": "print_out_1",
"meaning_zh": "列印",
"example_en": "Please print out two copies.",
"example_zh": "請印兩份出來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "print"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "print out",
"kind": "base"
},
{
"form_key": "prints out",
"kind": "third"
},
{
"form_key": "printing out",
"kind": "ing"
},
{
"form_key": "printed out",
"kind": "past"
},
{
"form_key": "print it out",
"kind": "separated_pronoun"
},
{
"form_key": "print them out",
"kind": "separated_pronoun"
},
{
"form_key": "prints it out",
"kind": "separated_pronoun"
},
{
"form_key": "prints them out",
"kind": "separated_pronoun"
},
{
"form_key": "printing it out",
"kind": "separated_pronoun"
},
{
"form_key": "printing them out",
"kind": "separated_pronoun"
},
{
"form_key": "printed it out",
"kind": "separated_pronoun"
},
{
"form_key": "printed them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "push aside",
"phrase": "push aside",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：push it aside",
"sense_id": "push_aside_1",
"meaning_zh": "推開",
"example_en": "He pushed aside the curtain.",
"example_zh": "他把簾子推開。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "push"
},
{
"seq": 2,
"role": "particle",
"text": "aside"
}
],
"forms": [
{
"form_key": "push aside",
"kind": "base"
},
{
"form_key": "pushes aside",
"kind": "third"
},
{
"form_key": "pushing aside",
"kind": "ing"
},
{
"form_key": "pushed aside",
"kind": "past"
},
{
"form_key": "push it aside",
"kind": "separated_pronoun"
},
{
"form_key": "push them aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushes it aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushes them aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushing it aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushing them aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushed it aside",
"kind": "separated_pronoun"
},
{
"form_key": "pushed them aside",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "read out",
"phrase": "read out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：read it out",
"sense_id": "read_out_1",
"meaning_zh": "朗讀",
"example_en": "The teacher read out our names.",
"example_zh": "老師唸出我們的名字。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "read"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "read out",
"kind": "base"
},
{
"form_key": "reads out",
"kind": "third"
},
{
"form_key": "reading out",
"kind": "ing"
},
{
"form_key": "read it out",
"kind": "separated_pronoun"
},
{
"form_key": "read them out",
"kind": "separated_pronoun"
},
{
"form_key": "reads it out",
"kind": "separated_pronoun"
},
{
"form_key": "reads them out",
"kind": "separated_pronoun"
},
{
"form_key": "reading it out",
"kind": "separated_pronoun"
},
{
"form_key": "reading them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "send back",
"phrase": "send back",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：send it back",
"sense_id": "send_back_1",
"meaning_zh": "退回",
"example_en": "I had to send back the shirt.",
"example_zh": "我得把那件襯衫退回去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "send"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "send back",
"kind": "base"
},
{
"form_key": "sends back",
"kind": "third"
},
{
"form_key": "sending back",
"kind": "ing"
},
{
"form_key": "sent back",
"kind": "past"
},
{
"form_key": "send it back",
"kind": "separated_pronoun"
},
{
"form_key": "send them back",
"kind": "separated_pronoun"
},
{
"form_key": "sends it back",
"kind": "separated_pronoun"
},
{
"form_key": "sends them back",
"kind": "separated_pronoun"
},
{
"form_key": "sending it back",
"kind": "separated_pronoun"
},
{
"form_key": "sending them back",
"kind": "separated_pronoun"
},
{
"form_key": "sent it back",
"kind": "separated_pronoun"
},
{
"form_key": "sent them back",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "send out",
"phrase": "send out",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：send it out",
"sense_id": "send_out_1",
"meaning_zh": "寄出",
"example_en": "We will send out the invitations tomorrow.",
"example_zh": "我們明天會寄出邀請函。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "send"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "send out",
"kind": "base"
},
{
"form_key": "sends out",
"kind": "third"
},
{
"form_key": "sending out",
"kind": "ing"
},
{
"form_key": "sent out",
"kind": "past"
},
{
"form_key": "send it out",
"kind": "separated_pronoun"
},
{
"form_key": "send them out",
"kind": "separated_pronoun"
},
{
"form_key": "sends it out",
"kind": "separated_pronoun"
},
{
"form_key": "sends them out",
"kind": "separated_pronoun"
},
{
"form_key": "sending it out",
"kind": "separated_pronoun"
},
{
"form_key": "sending them out",
"kind": "separated_pronoun"
},
{
"form_key": "sent it out",
"kind": "separated_pronoun"
},
{
"form_key": "sent them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "shut off",
"phrase": "shut off",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：shut it off",
"sense_id": "shut_off_1",
"meaning_zh": "關掉",
"example_en": "They shut off the water for repairs.",
"example_zh": "他們為了維修把水關掉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "shut"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "shut off",
"kind": "base"
},
{
"form_key": "shuts off",
"kind": "third"
},
{
"form_key": "shutting off",
"kind": "ing"
},
{
"form_key": "shut it off",
"kind": "separated_pronoun"
},
{
"form_key": "shut them off",
"kind": "separated_pronoun"
},
{
"form_key": "shuts it off",
"kind": "separated_pronoun"
},
{
"form_key": "shuts them off",
"kind": "separated_pronoun"
},
{
"form_key": "shutting it off",
"kind": "separated_pronoun"
},
{
"form_key": "shutting them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "slow down",
"phrase": "slow down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：slow it down",
"sense_id": "slow_down_1",
"meaning_zh": "放慢",
"example_en": "Please slow down the car.",
"example_zh": "請把車開慢一點。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "slow"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "slow down",
"kind": "base"
},
{
"form_key": "slows down",
"kind": "third"
},
{
"form_key": "slowing down",
"kind": "ing"
},
{
"form_key": "slowed down",
"kind": "past"
},
{
"form_key": "slow it down",
"kind": "separated_pronoun"
},
{
"form_key": "slow them down",
"kind": "separated_pronoun"
},
{
"form_key": "slows it down",
"kind": "separated_pronoun"
},
{
"form_key": "slows them down",
"kind": "separated_pronoun"
},
{
"form_key": "slowing it down",
"kind": "separated_pronoun"
},
{
"form_key": "slowing them down",
"kind": "separated_pronoun"
},
{
"form_key": "slowed it down",
"kind": "separated_pronoun"
},
{
"form_key": "slowed them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "speed up",
"phrase": "speed up",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：speed it up",
"sense_id": "speed_up_1",
"meaning_zh": "加速",
"example_en": "Good tools can speed up the work.",
"example_zh": "好的工具能加快工作速度。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "speed"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "speed up",
"kind": "base"
},
{
"form_key": "speeds up",
"kind": "third"
},
{
"form_key": "speeding up",
"kind": "ing"
},
{
"form_key": "sped up",
"kind": "past"
},
{
"form_key": "speed it up",
"kind": "separated_pronoun"
},
{
"form_key": "speed them up",
"kind": "separated_pronoun"
},
{
"form_key": "speeds it up",
"kind": "separated_pronoun"
},
{
"form_key": "speeds them up",
"kind": "separated_pronoun"
},
{
"form_key": "speeding it up",
"kind": "separated_pronoun"
},
{
"form_key": "speeding them up",
"kind": "separated_pronoun"
},
{
"form_key": "sped it up",
"kind": "separated_pronoun"
},
{
"form_key": "sped them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "split up",
"phrase": "split up",
"type": "phrasal_verb",
"separable": true,
"level": 5,
"note_zh": "代名詞放中間：split it up",
"sense_id": "split_up_1",
"meaning_zh": "分開",
"example_en": "The teacher split up the class into groups.",
"example_zh": "老師把全班分成幾組。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "split"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "split up",
"kind": "base"
},
{
"form_key": "splits up",
"kind": "third"
},
{
"form_key": "splitting up",
"kind": "ing"
},
{
"form_key": "split it up",
"kind": "separated_pronoun"
},
{
"form_key": "split them up",
"kind": "separated_pronoun"
},
{
"form_key": "splits it up",
"kind": "separated_pronoun"
},
{
"form_key": "splits them up",
"kind": "separated_pronoun"
},
{
"form_key": "splitting it up",
"kind": "separated_pronoun"
},
{
"form_key": "splitting them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "spread out",
"phrase": "spread out",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：spread it out",
"sense_id": "spread_out_1",
"meaning_zh": "攤開；散開",
"example_en": "He spread out the map on the table.",
"example_zh": "他把地圖攤在桌上。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "spread"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "spread out",
"kind": "base"
},
{
"form_key": "spreads out",
"kind": "third"
},
{
"form_key": "spreading out",
"kind": "ing"
},
{
"form_key": "spread it out",
"kind": "separated_pronoun"
},
{
"form_key": "spread them out",
"kind": "separated_pronoun"
},
{
"form_key": "spreads it out",
"kind": "separated_pronoun"
},
{
"form_key": "spreads them out",
"kind": "separated_pronoun"
},
{
"form_key": "spreading it out",
"kind": "separated_pronoun"
},
{
"form_key": "spreading them out",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "sum up",
"phrase": "sum up",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：sum it up",
"sense_id": "sum_up_1",
"meaning_zh": "總結",
"example_en": "Can you sum up the story in one sentence?",
"example_zh": "你能用一句話總結這個故事嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "sum"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "sum up",
"kind": "base"
},
{
"form_key": "sums up",
"kind": "third"
},
{
"form_key": "summing up",
"kind": "ing"
},
{
"form_key": "summed up",
"kind": "past"
},
{
"form_key": "sum it up",
"kind": "separated_pronoun"
},
{
"form_key": "sum them up",
"kind": "separated_pronoun"
},
{
"form_key": "sums it up",
"kind": "separated_pronoun"
},
{
"form_key": "sums them up",
"kind": "separated_pronoun"
},
{
"form_key": "summing it up",
"kind": "separated_pronoun"
},
{
"form_key": "summing them up",
"kind": "separated_pronoun"
},
{
"form_key": "summed it up",
"kind": "separated_pronoun"
},
{
"form_key": "summed them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "switch off",
"phrase": "switch off",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：switch it off",
"sense_id": "switch_off_1",
"meaning_zh": "關掉",
"example_en": "Please switch off your phone.",
"example_zh": "請把手機關掉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "switch"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "switch off",
"kind": "base"
},
{
"form_key": "switches off",
"kind": "third"
},
{
"form_key": "switching off",
"kind": "ing"
},
{
"form_key": "switched off",
"kind": "past"
},
{
"form_key": "switch it off",
"kind": "separated_pronoun"
},
{
"form_key": "switch them off",
"kind": "separated_pronoun"
},
{
"form_key": "switches it off",
"kind": "separated_pronoun"
},
{
"form_key": "switches them off",
"kind": "separated_pronoun"
},
{
"form_key": "switching it off",
"kind": "separated_pronoun"
},
{
"form_key": "switching them off",
"kind": "separated_pronoun"
},
{
"form_key": "switched it off",
"kind": "separated_pronoun"
},
{
"form_key": "switched them off",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "switch on",
"phrase": "switch on",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：switch it on",
"sense_id": "switch_on_1",
"meaning_zh": "打開",
"example_en": "He switched on the computer.",
"example_zh": "他打開了電腦。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "switch"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "switch on",
"kind": "base"
},
{
"form_key": "switches on",
"kind": "third"
},
{
"form_key": "switching on",
"kind": "ing"
},
{
"form_key": "switched on",
"kind": "past"
},
{
"form_key": "switch it on",
"kind": "separated_pronoun"
},
{
"form_key": "switch them on",
"kind": "separated_pronoun"
},
{
"form_key": "switches it on",
"kind": "separated_pronoun"
},
{
"form_key": "switches them on",
"kind": "separated_pronoun"
},
{
"form_key": "switching it on",
"kind": "separated_pronoun"
},
{
"form_key": "switching them on",
"kind": "separated_pronoun"
},
{
"form_key": "switched it on",
"kind": "separated_pronoun"
},
{
"form_key": "switched them on",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "think up",
"phrase": "think up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：think it up",
"sense_id": "think_up_1",
"meaning_zh": "想出",
"example_en": "We need to think up a good name.",
"example_zh": "我們得想出一個好名字。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "think"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "think up",
"kind": "base"
},
{
"form_key": "thinks up",
"kind": "third"
},
{
"form_key": "thinking up",
"kind": "ing"
},
{
"form_key": "thought up",
"kind": "past"
},
{
"form_key": "think it up",
"kind": "separated_pronoun"
},
{
"form_key": "think them up",
"kind": "separated_pronoun"
},
{
"form_key": "thinks it up",
"kind": "separated_pronoun"
},
{
"form_key": "thinks them up",
"kind": "separated_pronoun"
},
{
"form_key": "thinking it up",
"kind": "separated_pronoun"
},
{
"form_key": "thinking them up",
"kind": "separated_pronoun"
},
{
"form_key": "thought it up",
"kind": "separated_pronoun"
},
{
"form_key": "thought them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "tie up",
"phrase": "tie up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：tie it up",
"sense_id": "tie_up_1",
"meaning_zh": "綁住",
"example_en": "They tied up the boat at the dock.",
"example_zh": "他們把船綁在碼頭。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tie"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "tie up",
"kind": "base"
},
{
"form_key": "ties up",
"kind": "third"
},
{
"form_key": "tying up",
"kind": "ing"
},
{
"form_key": "tied up",
"kind": "past"
},
{
"form_key": "tie it up",
"kind": "separated_pronoun"
},
{
"form_key": "tie them up",
"kind": "separated_pronoun"
},
{
"form_key": "ties it up",
"kind": "separated_pronoun"
},
{
"form_key": "ties them up",
"kind": "separated_pronoun"
},
{
"form_key": "tying it up",
"kind": "separated_pronoun"
},
{
"form_key": "tying them up",
"kind": "separated_pronoun"
},
{
"form_key": "tied it up",
"kind": "separated_pronoun"
},
{
"form_key": "tied them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "tidy up",
"phrase": "tidy up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：tidy it up",
"sense_id": "tidy_up_1",
"meaning_zh": "整理",
"example_en": "I need to tidy up my desk.",
"example_zh": "我得整理一下書桌。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tidy"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "tidy up",
"kind": "base"
},
{
"form_key": "tidies up",
"kind": "third"
},
{
"form_key": "tidying up",
"kind": "ing"
},
{
"form_key": "tidied up",
"kind": "past"
},
{
"form_key": "tidy it up",
"kind": "separated_pronoun"
},
{
"form_key": "tidy them up",
"kind": "separated_pronoun"
},
{
"form_key": "tidies it up",
"kind": "separated_pronoun"
},
{
"form_key": "tidies them up",
"kind": "separated_pronoun"
},
{
"form_key": "tidying it up",
"kind": "separated_pronoun"
},
{
"form_key": "tidying them up",
"kind": "separated_pronoun"
},
{
"form_key": "tidied it up",
"kind": "separated_pronoun"
},
{
"form_key": "tidied them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "track down",
"phrase": "track down",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：track it down",
"sense_id": "track_down_1",
"meaning_zh": "追查到",
"example_en": "The police tracked down the thief.",
"example_zh": "警察追查到那個小偷。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "track"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "track down",
"kind": "base"
},
{
"form_key": "tracks down",
"kind": "third"
},
{
"form_key": "tracking down",
"kind": "ing"
},
{
"form_key": "tracked down",
"kind": "past"
},
{
"form_key": "track it down",
"kind": "separated_pronoun"
},
{
"form_key": "track them down",
"kind": "separated_pronoun"
},
{
"form_key": "tracks it down",
"kind": "separated_pronoun"
},
{
"form_key": "tracks them down",
"kind": "separated_pronoun"
},
{
"form_key": "tracking it down",
"kind": "separated_pronoun"
},
{
"form_key": "tracking them down",
"kind": "separated_pronoun"
},
{
"form_key": "tracked it down",
"kind": "separated_pronoun"
},
{
"form_key": "tracked them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "turn over",
"phrase": "turn over",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：turn it over",
"sense_id": "turn_over_1",
"meaning_zh": "翻面；移交",
"example_en": "Turn over the page.",
"example_zh": "把這頁翻過去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "turn"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "turn over",
"kind": "base"
},
{
"form_key": "turns over",
"kind": "third"
},
{
"form_key": "turning over",
"kind": "ing"
},
{
"form_key": "turned over",
"kind": "past"
},
{
"form_key": "turn it over",
"kind": "separated_pronoun"
},
{
"form_key": "turn them over",
"kind": "separated_pronoun"
},
{
"form_key": "turns it over",
"kind": "separated_pronoun"
},
{
"form_key": "turns them over",
"kind": "separated_pronoun"
},
{
"form_key": "turning it over",
"kind": "separated_pronoun"
},
{
"form_key": "turning them over",
"kind": "separated_pronoun"
},
{
"form_key": "turned it over",
"kind": "separated_pronoun"
},
{
"form_key": "turned them over",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "warm up",
"phrase": "warm up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：warm it up",
"sense_id": "warm_up_1",
"meaning_zh": "加熱；熱身",
"example_en": "I will warm up the soup.",
"example_zh": "我來把湯熱一下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "warm"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "warm up",
"kind": "base"
},
{
"form_key": "warms up",
"kind": "third"
},
{
"form_key": "warming up",
"kind": "ing"
},
{
"form_key": "warmed up",
"kind": "past"
},
{
"form_key": "warm it up",
"kind": "separated_pronoun"
},
{
"form_key": "warm them up",
"kind": "separated_pronoun"
},
{
"form_key": "warms it up",
"kind": "separated_pronoun"
},
{
"form_key": "warms them up",
"kind": "separated_pronoun"
},
{
"form_key": "warming it up",
"kind": "separated_pronoun"
},
{
"form_key": "warming them up",
"kind": "separated_pronoun"
},
{
"form_key": "warmed it up",
"kind": "separated_pronoun"
},
{
"form_key": "warmed them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "wash away",
"phrase": "wash away",
"type": "phrasal_verb",
"separable": true,
"level": 3,
"note_zh": "代名詞放中間：wash it away",
"sense_id": "wash_away_1",
"meaning_zh": "沖走",
"example_en": "The rain washed away the footprints.",
"example_zh": "雨水沖走了腳印。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wash"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "wash away",
"kind": "base"
},
{
"form_key": "washes away",
"kind": "third"
},
{
"form_key": "washing away",
"kind": "ing"
},
{
"form_key": "washed away",
"kind": "past"
},
{
"form_key": "wash it away",
"kind": "separated_pronoun"
},
{
"form_key": "wash them away",
"kind": "separated_pronoun"
},
{
"form_key": "washes it away",
"kind": "separated_pronoun"
},
{
"form_key": "washes them away",
"kind": "separated_pronoun"
},
{
"form_key": "washing it away",
"kind": "separated_pronoun"
},
{
"form_key": "washing them away",
"kind": "separated_pronoun"
},
{
"form_key": "washed it away",
"kind": "separated_pronoun"
},
{
"form_key": "washed them away",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "water down",
"phrase": "water down",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：water it down",
"sense_id": "water_down_1",
"meaning_zh": "稀釋；削弱",
"example_en": "They watered down the juice.",
"example_zh": "他們把果汁稀釋了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "water"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "water down",
"kind": "base"
},
{
"form_key": "waters down",
"kind": "third"
},
{
"form_key": "watering down",
"kind": "ing"
},
{
"form_key": "watered down",
"kind": "past"
},
{
"form_key": "water it down",
"kind": "separated_pronoun"
},
{
"form_key": "water them down",
"kind": "separated_pronoun"
},
{
"form_key": "waters it down",
"kind": "separated_pronoun"
},
{
"form_key": "waters them down",
"kind": "separated_pronoun"
},
{
"form_key": "watering it down",
"kind": "separated_pronoun"
},
{
"form_key": "watering them down",
"kind": "separated_pronoun"
},
{
"form_key": "watered it down",
"kind": "separated_pronoun"
},
{
"form_key": "watered them down",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "wind up",
"phrase": "wind up",
"type": "phrasal_verb",
"separable": true,
"level": 2,
"note_zh": "代名詞放中間：wind it up",
"sense_id": "wind_up_1",
"meaning_zh": "結束；上發條",
"example_en": "He wound up the old clock.",
"example_zh": "他替那座老鐘上發條。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wind"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "wind up",
"kind": "base"
},
{
"form_key": "winds up",
"kind": "third"
},
{
"form_key": "winding up",
"kind": "ing"
},
{
"form_key": "wound up",
"kind": "past"
},
{
"form_key": "wind it up",
"kind": "separated_pronoun"
},
{
"form_key": "wind them up",
"kind": "separated_pronoun"
},
{
"form_key": "winds it up",
"kind": "separated_pronoun"
},
{
"form_key": "winds them up",
"kind": "separated_pronoun"
},
{
"form_key": "winding it up",
"kind": "separated_pronoun"
},
{
"form_key": "winding them up",
"kind": "separated_pronoun"
},
{
"form_key": "wound it up",
"kind": "separated_pronoun"
},
{
"form_key": "wound them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "wrap up",
"phrase": "wrap up",
"type": "phrasal_verb",
"separable": true,
"level": 4,
"note_zh": "代名詞放中間：wrap it up",
"sense_id": "wrap_up_1",
"meaning_zh": "包裝；結束",
"example_en": "Let's wrap up the meeting.",
"example_zh": "我們把會議收尾吧。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wrap"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "wrap up",
"kind": "base"
},
{
"form_key": "wraps up",
"kind": "third"
},
{
"form_key": "wrapping up",
"kind": "ing"
},
{
"form_key": "wrapped up",
"kind": "past"
},
{
"form_key": "wrap it up",
"kind": "separated_pronoun"
},
{
"form_key": "wrap them up",
"kind": "separated_pronoun"
},
{
"form_key": "wraps it up",
"kind": "separated_pronoun"
},
{
"form_key": "wraps them up",
"kind": "separated_pronoun"
},
{
"form_key": "wrapping it up",
"kind": "separated_pronoun"
},
{
"form_key": "wrapping them up",
"kind": "separated_pronoun"
},
{
"form_key": "wrapped it up",
"kind": "separated_pronoun"
},
{
"form_key": "wrapped them up",
"kind": "separated_pronoun"
}
]
},
{
"phrase_key": "break in",
"phrase": "break in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "break_in_1",
"meaning_zh": "闖入",
"example_en": "Someone tried to break in last night.",
"example_zh": "昨晚有人試圖闖入。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "break"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "break in",
"kind": "base"
},
{
"form_key": "breaks in",
"kind": "third"
},
{
"form_key": "breaking in",
"kind": "ing"
},
{
"form_key": "broke in",
"kind": "past"
},
{
"form_key": "broken in",
"kind": "past"
}
]
},
{
"phrase_key": "break out",
"phrase": "break out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "break_out_1",
"meaning_zh": "爆發",
"example_en": "A fire broke out in the kitchen.",
"example_zh": "廚房發生火災。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "break"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "break out",
"kind": "base"
},
{
"form_key": "breaks out",
"kind": "third"
},
{
"form_key": "breaking out",
"kind": "ing"
},
{
"form_key": "broke out",
"kind": "past"
},
{
"form_key": "broken out",
"kind": "past"
}
]
},
{
"phrase_key": "break up",
"phrase": "break up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "break_up_1",
"meaning_zh": "分手；解散",
"example_en": "They broke up last summer.",
"example_zh": "他們去年夏天分手了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "break"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "break up",
"kind": "base"
},
{
"form_key": "breaks up",
"kind": "third"
},
{
"form_key": "breaking up",
"kind": "ing"
},
{
"form_key": "broke up",
"kind": "past"
},
{
"form_key": "broken up",
"kind": "past"
}
]
},
{
"phrase_key": "calm down",
"phrase": "calm down",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "calm_down_1",
"meaning_zh": "冷靜下來",
"example_en": "Sit down and calm down.",
"example_zh": "坐下來冷靜一下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "calm"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "calm down",
"kind": "base"
},
{
"form_key": "calms down",
"kind": "third"
},
{
"form_key": "calming down",
"kind": "ing"
},
{
"form_key": "calmed down",
"kind": "past"
}
]
},
{
"phrase_key": "catch on",
"phrase": "catch on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "catch_on_1",
"meaning_zh": "流行；理解",
"example_en": "The new dance caught on quickly.",
"example_zh": "那支新舞很快就流行起來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "catch"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "catch on",
"kind": "base"
},
{
"form_key": "catches on",
"kind": "third"
},
{
"form_key": "catching on",
"kind": "ing"
},
{
"form_key": "caught on",
"kind": "past"
}
]
},
{
"phrase_key": "catch up",
"phrase": "catch up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "catch_up_1",
"meaning_zh": "趕上",
"example_en": "You go first; I will catch up.",
"example_zh": "你先走，我會趕上。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "catch"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "catch up",
"kind": "base"
},
{
"form_key": "catches up",
"kind": "third"
},
{
"form_key": "catching up",
"kind": "ing"
},
{
"form_key": "caught up",
"kind": "past"
}
]
},
{
"phrase_key": "check in",
"phrase": "check in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "check_in_1",
"meaning_zh": "報到；入住",
"example_en": "We can check in after three o'clock.",
"example_zh": "我們三點後可以辦理入住。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "check"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "check in",
"kind": "base"
},
{
"form_key": "checks in",
"kind": "third"
},
{
"form_key": "checking in",
"kind": "ing"
},
{
"form_key": "checked in",
"kind": "past"
}
]
},
{
"phrase_key": "close down",
"phrase": "close down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "close_down_1",
"meaning_zh": "倒閉",
"example_en": "The old theater closed down.",
"example_zh": "那家老戲院倒閉了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "close"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "close down",
"kind": "base"
},
{
"form_key": "closes down",
"kind": "third"
},
{
"form_key": "closing down",
"kind": "ing"
},
{
"form_key": "closed down",
"kind": "past"
}
]
},
{
"phrase_key": "come about",
"phrase": "come about",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_about_1",
"meaning_zh": "發生",
"example_en": "How did this change come about?",
"example_zh": "這個改變是怎麼發生的？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "about"
}
],
"forms": [
{
"form_key": "come about",
"kind": "base"
},
{
"form_key": "comes about",
"kind": "third"
},
{
"form_key": "coming about",
"kind": "ing"
},
{
"form_key": "came about",
"kind": "past"
}
]
},
{
"phrase_key": "come along",
"phrase": "come along",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_along_1",
"meaning_zh": "一起來；進展",
"example_en": "Do you want to come along?",
"example_zh": "你要一起來嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "along"
}
],
"forms": [
{
"form_key": "come along",
"kind": "base"
},
{
"form_key": "comes along",
"kind": "third"
},
{
"form_key": "coming along",
"kind": "ing"
},
{
"form_key": "came along",
"kind": "past"
}
]
},
{
"phrase_key": "come by",
"phrase": "come by",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_by_1",
"meaning_zh": "順路來訪",
"example_en": "You can come by anytime.",
"example_zh": "你隨時可以過來坐坐。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "by"
}
],
"forms": [
{
"form_key": "come by",
"kind": "base"
},
{
"form_key": "comes by",
"kind": "third"
},
{
"form_key": "coming by",
"kind": "ing"
},
{
"form_key": "came by",
"kind": "past"
}
]
},
{
"phrase_key": "come down",
"phrase": "come down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_down_1",
"meaning_zh": "下降",
"example_en": "Prices will come down next month.",
"example_zh": "價格下個月會降。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "come down",
"kind": "base"
},
{
"form_key": "comes down",
"kind": "third"
},
{
"form_key": "coming down",
"kind": "ing"
},
{
"form_key": "came down",
"kind": "past"
}
]
},
{
"phrase_key": "come in",
"phrase": "come in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_in_1",
"meaning_zh": "進來",
"example_en": "Please come in and sit down.",
"example_zh": "請進來坐。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "come in",
"kind": "base"
},
{
"form_key": "comes in",
"kind": "third"
},
{
"form_key": "coming in",
"kind": "ing"
},
{
"form_key": "came in",
"kind": "past"
}
]
},
{
"phrase_key": "come off",
"phrase": "come off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_off_1",
"meaning_zh": "脫落",
"example_en": "A button came off my shirt.",
"example_zh": "我襯衫上一顆釦子掉了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "come off",
"kind": "base"
},
{
"form_key": "comes off",
"kind": "third"
},
{
"form_key": "coming off",
"kind": "ing"
},
{
"form_key": "came off",
"kind": "past"
}
]
},
{
"phrase_key": "come on",
"phrase": "come on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_on_1",
"meaning_zh": "快點；開始",
"example_en": "Come on, we will be late.",
"example_zh": "快點，我們要遲到了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "come on",
"kind": "base"
},
{
"form_key": "comes on",
"kind": "third"
},
{
"form_key": "coming on",
"kind": "ing"
},
{
"form_key": "came on",
"kind": "past"
}
]
},
{
"phrase_key": "come out",
"phrase": "come out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_out_1",
"meaning_zh": "出來；出版",
"example_en": "Her new book will come out in May.",
"example_zh": "她的新書五月出版。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "come out",
"kind": "base"
},
{
"form_key": "comes out",
"kind": "third"
},
{
"form_key": "coming out",
"kind": "ing"
},
{
"form_key": "came out",
"kind": "past"
}
]
},
{
"phrase_key": "come over",
"phrase": "come over",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_over_1",
"meaning_zh": "過來",
"example_en": "Why don't you come over for dinner?",
"example_zh": "你要不要過來吃晚餐？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "come over",
"kind": "base"
},
{
"form_key": "comes over",
"kind": "third"
},
{
"form_key": "coming over",
"kind": "ing"
},
{
"form_key": "came over",
"kind": "past"
}
]
},
{
"phrase_key": "cool down",
"phrase": "cool down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "cool_down_1",
"meaning_zh": "冷卻",
"example_en": "Let the soup cool down first.",
"example_zh": "先讓湯涼一下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "cool"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "cool down",
"kind": "base"
},
{
"form_key": "cools down",
"kind": "third"
},
{
"form_key": "cooling down",
"kind": "ing"
},
{
"form_key": "cooled down",
"kind": "past"
}
]
},
{
"phrase_key": "die out",
"phrase": "die out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "die_out_1",
"meaning_zh": "絕種",
"example_en": "Many old customs are dying out.",
"example_zh": "許多老習俗正在消失。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "die"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "die out",
"kind": "base"
},
{
"form_key": "dies out",
"kind": "third"
},
{
"form_key": "dying out",
"kind": "ing"
},
{
"form_key": "died out",
"kind": "past"
}
]
},
{
"phrase_key": "doze off",
"phrase": "doze off",
"type": "phrasal_verb",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "doze_off_1",
"meaning_zh": "打瞌睡",
"example_en": "I dozed off during the movie.",
"example_zh": "我看電影看到打瞌睡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "doze"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "doze off",
"kind": "base"
},
{
"form_key": "dozes off",
"kind": "third"
},
{
"form_key": "dozing off",
"kind": "ing"
},
{
"form_key": "dozed off",
"kind": "past"
}
]
},
{
"phrase_key": "drop by",
"phrase": "drop by",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "drop_by_1",
"meaning_zh": "順道拜訪",
"example_en": "Feel free to drop by my office.",
"example_zh": "歡迎順道來我辦公室。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "drop"
},
{
"seq": 2,
"role": "particle",
"text": "by"
}
],
"forms": [
{
"form_key": "drop by",
"kind": "base"
},
{
"form_key": "drops by",
"kind": "third"
},
{
"form_key": "dropping by",
"kind": "ing"
},
{
"form_key": "dropped by",
"kind": "past"
}
]
},
{
"phrase_key": "drop out",
"phrase": "drop out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "drop_out_1",
"meaning_zh": "退出；輟學",
"example_en": "He dropped out of college.",
"example_zh": "他大學輟學了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "drop"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "drop out",
"kind": "base"
},
{
"form_key": "drops out",
"kind": "third"
},
{
"form_key": "dropping out",
"kind": "ing"
},
{
"form_key": "dropped out",
"kind": "past"
}
]
},
{
"phrase_key": "eat out",
"phrase": "eat out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "eat_out_1",
"meaning_zh": "外食",
"example_en": "We eat out every Friday.",
"example_zh": "我們每週五都外食。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "eat"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "eat out",
"kind": "base"
},
{
"form_key": "eats out",
"kind": "third"
},
{
"form_key": "eating out",
"kind": "ing"
},
{
"form_key": "ate out",
"kind": "past"
},
{
"form_key": "eaten out",
"kind": "past"
}
]
},
{
"phrase_key": "end up",
"phrase": "end up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "end_up_1",
"meaning_zh": "最後變成",
"example_en": "We ended up staying home.",
"example_zh": "我們最後待在家裡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "end"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "end up",
"kind": "base"
},
{
"form_key": "ends up",
"kind": "third"
},
{
"form_key": "ending up",
"kind": "ing"
},
{
"form_key": "ended up",
"kind": "past"
}
]
},
{
"phrase_key": "fade away",
"phrase": "fade away",
"type": "phrasal_verb",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "fade_away_1",
"meaning_zh": "逐漸消失",
"example_en": "The sound slowly faded away.",
"example_zh": "那聲音慢慢消失了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fade"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "fade away",
"kind": "base"
},
{
"form_key": "fades away",
"kind": "third"
},
{
"form_key": "fading away",
"kind": "ing"
},
{
"form_key": "faded away",
"kind": "past"
}
]
},
{
"phrase_key": "fall apart",
"phrase": "fall apart",
"type": "phrasal_verb",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "fall_apart_1",
"meaning_zh": "瓦解",
"example_en": "My old bag is falling apart.",
"example_zh": "我的舊包包快解體了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "apart"
}
],
"forms": [
{
"form_key": "fall apart",
"kind": "base"
},
{
"form_key": "falls apart",
"kind": "third"
},
{
"form_key": "falling apart",
"kind": "ing"
},
{
"form_key": "fell apart",
"kind": "past"
},
{
"form_key": "fallen apart",
"kind": "past"
}
]
},
{
"phrase_key": "fall behind",
"phrase": "fall behind",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_behind_1",
"meaning_zh": "落後",
"example_en": "Don't fall behind in your studies.",
"example_zh": "功課別落後了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "behind"
}
],
"forms": [
{
"form_key": "fall behind",
"kind": "base"
},
{
"form_key": "falls behind",
"kind": "third"
},
{
"form_key": "falling behind",
"kind": "ing"
},
{
"form_key": "fell behind",
"kind": "past"
},
{
"form_key": "fallen behind",
"kind": "past"
}
]
},
{
"phrase_key": "fall down",
"phrase": "fall down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_down_1",
"meaning_zh": "跌倒",
"example_en": "The child fell down on the ice.",
"example_zh": "那孩子在冰上跌倒了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "fall down",
"kind": "base"
},
{
"form_key": "falls down",
"kind": "third"
},
{
"form_key": "falling down",
"kind": "ing"
},
{
"form_key": "fell down",
"kind": "past"
},
{
"form_key": "fallen down",
"kind": "past"
}
]
},
{
"phrase_key": "fall off",
"phrase": "fall off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_off_1",
"meaning_zh": "掉落；減少",
"example_en": "He fell off his bike.",
"example_zh": "他從腳踏車上摔下來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "fall off",
"kind": "base"
},
{
"form_key": "falls off",
"kind": "third"
},
{
"form_key": "falling off",
"kind": "ing"
},
{
"form_key": "fell off",
"kind": "past"
},
{
"form_key": "fallen off",
"kind": "past"
}
]
},
{
"phrase_key": "fall out",
"phrase": "fall out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_out_1",
"meaning_zh": "脫落；鬧翻",
"example_en": "His first tooth fell out yesterday.",
"example_zh": "他的第一顆牙昨天掉了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "fall out",
"kind": "base"
},
{
"form_key": "falls out",
"kind": "third"
},
{
"form_key": "falling out",
"kind": "ing"
},
{
"form_key": "fell out",
"kind": "past"
},
{
"form_key": "fallen out",
"kind": "past"
}
]
},
{
"phrase_key": "fall through",
"phrase": "fall through",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_through_1",
"meaning_zh": "落空",
"example_en": "Our travel plans fell through.",
"example_zh": "我們的旅行計畫落空了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "particle",
"text": "through"
}
],
"forms": [
{
"form_key": "fall through",
"kind": "base"
},
{
"form_key": "falls through",
"kind": "third"
},
{
"form_key": "falling through",
"kind": "ing"
},
{
"form_key": "fell through",
"kind": "past"
},
{
"form_key": "fallen through",
"kind": "past"
}
]
},
{
"phrase_key": "get along",
"phrase": "get along",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_along_1",
"meaning_zh": "相處",
"example_en": "The two brothers get along well.",
"example_zh": "那兩兄弟處得很好。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "along"
}
],
"forms": [
{
"form_key": "get along",
"kind": "base"
},
{
"form_key": "gets along",
"kind": "third"
},
{
"form_key": "getting along",
"kind": "ing"
},
{
"form_key": "got along",
"kind": "past"
},
{
"form_key": "gotten along",
"kind": "past"
}
]
},
{
"phrase_key": "get away",
"phrase": "get away",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_away_1",
"meaning_zh": "逃脫",
"example_en": "The thief managed to get away.",
"example_zh": "小偷逃掉了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "get away",
"kind": "base"
},
{
"form_key": "gets away",
"kind": "third"
},
{
"form_key": "getting away",
"kind": "ing"
},
{
"form_key": "got away",
"kind": "past"
},
{
"form_key": "gotten away",
"kind": "past"
}
]
},
{
"phrase_key": "get back",
"phrase": "get back",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_back_1",
"meaning_zh": "回來",
"example_en": "What time did you get back?",
"example_zh": "你幾點回來的？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "get back",
"kind": "base"
},
{
"form_key": "gets back",
"kind": "third"
},
{
"form_key": "getting back",
"kind": "ing"
},
{
"form_key": "got back",
"kind": "past"
},
{
"form_key": "gotten back",
"kind": "past"
}
]
},
{
"phrase_key": "get by",
"phrase": "get by",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_by_1",
"meaning_zh": "勉強度日",
"example_en": "We can get by on one salary.",
"example_zh": "我們靠一份薪水還過得去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "by"
}
],
"forms": [
{
"form_key": "get by",
"kind": "base"
},
{
"form_key": "gets by",
"kind": "third"
},
{
"form_key": "getting by",
"kind": "ing"
},
{
"form_key": "got by",
"kind": "past"
},
{
"form_key": "gotten by",
"kind": "past"
}
]
},
{
"phrase_key": "get in",
"phrase": "get in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_in_1",
"meaning_zh": "進入；抵達",
"example_en": "What time does your train get in?",
"example_zh": "你的火車幾點到？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "get in",
"kind": "base"
},
{
"form_key": "gets in",
"kind": "third"
},
{
"form_key": "getting in",
"kind": "ing"
},
{
"form_key": "got in",
"kind": "past"
},
{
"form_key": "gotten in",
"kind": "past"
}
]
},
{
"phrase_key": "get off",
"phrase": "get off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_off_1",
"meaning_zh": "下車",
"example_en": "We get off at the next stop.",
"example_zh": "我們下一站下車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "get off",
"kind": "base"
},
{
"form_key": "gets off",
"kind": "third"
},
{
"form_key": "getting off",
"kind": "ing"
},
{
"form_key": "got off",
"kind": "past"
},
{
"form_key": "gotten off",
"kind": "past"
}
]
},
{
"phrase_key": "get on",
"phrase": "get on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_on_1",
"meaning_zh": "上車",
"example_en": "Get on the bus before it leaves.",
"example_zh": "公車開走前快上車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "get on",
"kind": "base"
},
{
"form_key": "gets on",
"kind": "third"
},
{
"form_key": "getting on",
"kind": "ing"
},
{
"form_key": "got on",
"kind": "past"
},
{
"form_key": "gotten on",
"kind": "past"
}
]
},
{
"phrase_key": "get out",
"phrase": "get out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_out_1",
"meaning_zh": "出去",
"example_en": "Get out of the water now.",
"example_zh": "現在從水裡出來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "get out",
"kind": "base"
},
{
"form_key": "gets out",
"kind": "third"
},
{
"form_key": "getting out",
"kind": "ing"
},
{
"form_key": "got out",
"kind": "past"
},
{
"form_key": "gotten out",
"kind": "past"
}
]
},
{
"phrase_key": "give in",
"phrase": "give in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "give_in_1",
"meaning_zh": "屈服",
"example_en": "He finally gave in and said yes.",
"example_zh": "他最後屈服答應了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "give"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "give in",
"kind": "base"
},
{
"form_key": "gives in",
"kind": "third"
},
{
"form_key": "giving in",
"kind": "ing"
},
{
"form_key": "gave in",
"kind": "past"
},
{
"form_key": "given in",
"kind": "past"
}
]
},
{
"phrase_key": "go ahead",
"phrase": "go ahead",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "go_ahead_1",
"meaning_zh": "儘管做",
"example_en": "Go ahead and start without me.",
"example_zh": "你們先開始，不用等我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "ahead"
}
],
"forms": [
{
"form_key": "go ahead",
"kind": "base"
},
{
"form_key": "goes ahead",
"kind": "third"
},
{
"form_key": "going ahead",
"kind": "ing"
},
{
"form_key": "went ahead",
"kind": "past"
},
{
"form_key": "gone ahead",
"kind": "past"
}
]
},
{
"phrase_key": "go away",
"phrase": "go away",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_away_1",
"meaning_zh": "走開",
"example_en": "I wish this headache would go away.",
"example_zh": "真希望這頭痛快點消失。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "go away",
"kind": "base"
},
{
"form_key": "goes away",
"kind": "third"
},
{
"form_key": "going away",
"kind": "ing"
},
{
"form_key": "went away",
"kind": "past"
},
{
"form_key": "gone away",
"kind": "past"
}
]
},
{
"phrase_key": "go by",
"phrase": "go by",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_by_1",
"meaning_zh": "經過；流逝",
"example_en": "Two years went by quickly.",
"example_zh": "兩年很快就過去了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "by"
}
],
"forms": [
{
"form_key": "go by",
"kind": "base"
},
{
"form_key": "goes by",
"kind": "third"
},
{
"form_key": "going by",
"kind": "ing"
},
{
"form_key": "went by",
"kind": "past"
},
{
"form_key": "gone by",
"kind": "past"
}
]
},
{
"phrase_key": "go down",
"phrase": "go down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_down_1",
"meaning_zh": "下降",
"example_en": "The temperature will go down tonight.",
"example_zh": "今晚氣溫會下降。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "go down",
"kind": "base"
},
{
"form_key": "goes down",
"kind": "third"
},
{
"form_key": "going down",
"kind": "ing"
},
{
"form_key": "went down",
"kind": "past"
},
{
"form_key": "gone down",
"kind": "past"
}
]
},
{
"phrase_key": "go off",
"phrase": "go off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_off_1",
"meaning_zh": "響起；爆炸",
"example_en": "My alarm went off at five.",
"example_zh": "我的鬧鐘五點響了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "go off",
"kind": "base"
},
{
"form_key": "goes off",
"kind": "third"
},
{
"form_key": "going off",
"kind": "ing"
},
{
"form_key": "went off",
"kind": "past"
},
{
"form_key": "gone off",
"kind": "past"
}
]
},
{
"phrase_key": "go out",
"phrase": "go out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_out_1",
"meaning_zh": "外出；熄滅",
"example_en": "Do you want to go out for dinner?",
"example_zh": "你想出去吃晚餐嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "go out",
"kind": "base"
},
{
"form_key": "goes out",
"kind": "third"
},
{
"form_key": "going out",
"kind": "ing"
},
{
"form_key": "went out",
"kind": "past"
},
{
"form_key": "gone out",
"kind": "past"
}
]
},
{
"phrase_key": "go over",
"phrase": "go over",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_over_1",
"meaning_zh": "複習；檢查",
"example_en": "Let's go over the answers together.",
"example_zh": "我們一起檢查答案吧。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "go over",
"kind": "base"
},
{
"form_key": "goes over",
"kind": "third"
},
{
"form_key": "going over",
"kind": "ing"
},
{
"form_key": "went over",
"kind": "past"
},
{
"form_key": "gone over",
"kind": "past"
}
]
},
{
"phrase_key": "go through",
"phrase": "go through",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_through_1",
"meaning_zh": "經歷；檢查",
"example_en": "She went through a difficult time.",
"example_zh": "她經歷了一段艱難的時期。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "through"
}
],
"forms": [
{
"form_key": "go through",
"kind": "base"
},
{
"form_key": "goes through",
"kind": "third"
},
{
"form_key": "going through",
"kind": "ing"
},
{
"form_key": "went through",
"kind": "past"
},
{
"form_key": "gone through",
"kind": "past"
}
]
},
{
"phrase_key": "go up",
"phrase": "go up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_up_1",
"meaning_zh": "上升",
"example_en": "Rent will go up next year.",
"example_zh": "房租明年會漲。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "go up",
"kind": "base"
},
{
"form_key": "goes up",
"kind": "third"
},
{
"form_key": "going up",
"kind": "ing"
},
{
"form_key": "went up",
"kind": "past"
},
{
"form_key": "gone up",
"kind": "past"
}
]
},
{
"phrase_key": "hang on",
"phrase": "hang on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hang_on_1",
"meaning_zh": "稍等；堅持",
"example_en": "Hang on a second.",
"example_zh": "等一下下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hang"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "hang on",
"kind": "base"
},
{
"form_key": "hangs on",
"kind": "third"
},
{
"form_key": "hanging on",
"kind": "ing"
},
{
"form_key": "hung on",
"kind": "past"
}
]
},
{
"phrase_key": "hang out",
"phrase": "hang out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hang_out_1",
"meaning_zh": "閒晃",
"example_en": "We hang out at the park after school.",
"example_zh": "我們放學後在公園閒晃。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hang"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "hang out",
"kind": "base"
},
{
"form_key": "hangs out",
"kind": "third"
},
{
"form_key": "hanging out",
"kind": "ing"
},
{
"form_key": "hung out",
"kind": "past"
}
]
},
{
"phrase_key": "hold on",
"phrase": "hold on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hold_on_1",
"meaning_zh": "稍等；抓緊",
"example_en": "Hold on, I will check.",
"example_zh": "等一下，我查查看。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hold"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "hold on",
"kind": "base"
},
{
"form_key": "holds on",
"kind": "third"
},
{
"form_key": "holding on",
"kind": "ing"
},
{
"form_key": "held on",
"kind": "past"
}
]
},
{
"phrase_key": "hurry up",
"phrase": "hurry up",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "hurry_up_1",
"meaning_zh": "趕快",
"example_en": "Hurry up or we will miss the bus.",
"example_zh": "快點，不然會錯過公車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hurry"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "hurry up",
"kind": "base"
},
{
"form_key": "hurries up",
"kind": "third"
},
{
"form_key": "hurrying up",
"kind": "ing"
},
{
"form_key": "hurried up",
"kind": "past"
}
]
},
{
"phrase_key": "keep on",
"phrase": "keep on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "keep_on_1",
"meaning_zh": "繼續",
"example_en": "He kept on talking.",
"example_zh": "他一直講個不停。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "keep on",
"kind": "base"
},
{
"form_key": "keeps on",
"kind": "third"
},
{
"form_key": "keeping on",
"kind": "ing"
},
{
"form_key": "kept on",
"kind": "past"
}
]
},
{
"phrase_key": "lie down",
"phrase": "lie down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "lie_down_1",
"meaning_zh": "躺下",
"example_en": "You look tired; go lie down.",
"example_zh": "你看起來很累，去躺一下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lie"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "lie down",
"kind": "base"
},
{
"form_key": "lies down",
"kind": "third"
},
{
"form_key": "lying down",
"kind": "ing"
},
{
"form_key": "lay down",
"kind": "past"
},
{
"form_key": "lain down",
"kind": "past"
}
]
},
{
"phrase_key": "line up",
"phrase": "line up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "line_up_1",
"meaning_zh": "排隊",
"example_en": "Students line up for lunch.",
"example_zh": "學生排隊領午餐。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "line"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "line up",
"kind": "base"
},
{
"form_key": "lines up",
"kind": "third"
},
{
"form_key": "lining up",
"kind": "ing"
},
{
"form_key": "lined up",
"kind": "past"
}
]
},
{
"phrase_key": "log in",
"phrase": "log in",
"type": "phrasal_verb",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "log_in_1",
"meaning_zh": "登入",
"example_en": "You need a password to log in.",
"example_zh": "你需要密碼才能登入。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "log"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "log in",
"kind": "base"
},
{
"form_key": "logs in",
"kind": "third"
},
{
"form_key": "logging in",
"kind": "ing"
},
{
"form_key": "logged in",
"kind": "past"
}
]
},
{
"phrase_key": "log out",
"phrase": "log out",
"type": "phrasal_verb",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "log_out_1",
"meaning_zh": "登出",
"example_en": "Don't forget to log out.",
"example_zh": "別忘了登出。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "log"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "log out",
"kind": "base"
},
{
"form_key": "logs out",
"kind": "third"
},
{
"form_key": "logging out",
"kind": "ing"
},
{
"form_key": "logged out",
"kind": "past"
}
]
},
{
"phrase_key": "look back",
"phrase": "look back",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "look_back_1",
"meaning_zh": "回顧",
"example_en": "When I look back, I feel lucky.",
"example_zh": "回頭看，我覺得很幸運。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "particle",
"text": "back"
}
],
"forms": [
{
"form_key": "look back",
"kind": "base"
},
{
"form_key": "looks back",
"kind": "third"
},
{
"form_key": "looking back",
"kind": "ing"
},
{
"form_key": "looked back",
"kind": "past"
}
]
},
{
"phrase_key": "look out",
"phrase": "look out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "look_out_1",
"meaning_zh": "小心",
"example_en": "Look out! A car is coming.",
"example_zh": "小心！有車來了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "look out",
"kind": "base"
},
{
"form_key": "looks out",
"kind": "third"
},
{
"form_key": "looking out",
"kind": "ing"
},
{
"form_key": "looked out",
"kind": "past"
}
]
},
{
"phrase_key": "move in",
"phrase": "move in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "move_in_1",
"meaning_zh": "搬入",
"example_en": "Our new neighbors will move in tomorrow.",
"example_zh": "新鄰居明天會搬進來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "move"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "move in",
"kind": "base"
},
{
"form_key": "moves in",
"kind": "third"
},
{
"form_key": "moving in",
"kind": "ing"
},
{
"form_key": "moved in",
"kind": "past"
}
]
},
{
"phrase_key": "move on",
"phrase": "move on",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "move_on_1",
"meaning_zh": "繼續前進",
"example_en": "Let's move on to the next question.",
"example_zh": "我們繼續下一題吧。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "move"
},
{
"seq": 2,
"role": "particle",
"text": "on"
}
],
"forms": [
{
"form_key": "move on",
"kind": "base"
},
{
"form_key": "moves on",
"kind": "third"
},
{
"form_key": "moving on",
"kind": "ing"
},
{
"form_key": "moved on",
"kind": "past"
}
]
},
{
"phrase_key": "move out",
"phrase": "move out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "move_out_1",
"meaning_zh": "搬出",
"example_en": "He plans to move out after graduation.",
"example_zh": "他打算畢業後搬出去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "move"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "move out",
"kind": "base"
},
{
"form_key": "moves out",
"kind": "third"
},
{
"form_key": "moving out",
"kind": "ing"
},
{
"form_key": "moved out",
"kind": "past"
}
]
},
{
"phrase_key": "pass away",
"phrase": "pass away",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pass_away_1",
"meaning_zh": "過世",
"example_en": "Her grandfather passed away last winter.",
"example_zh": "她爺爺去年冬天過世了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pass"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "pass away",
"kind": "base"
},
{
"form_key": "passes away",
"kind": "third"
},
{
"form_key": "passing away",
"kind": "ing"
},
{
"form_key": "passed away",
"kind": "past"
}
]
},
{
"phrase_key": "pass by",
"phrase": "pass by",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pass_by_1",
"meaning_zh": "經過",
"example_en": "I pass by the school every morning.",
"example_zh": "我每天早上都會經過學校。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pass"
},
{
"seq": 2,
"role": "particle",
"text": "by"
}
],
"forms": [
{
"form_key": "pass by",
"kind": "base"
},
{
"form_key": "passes by",
"kind": "third"
},
{
"form_key": "passing by",
"kind": "ing"
},
{
"form_key": "passed by",
"kind": "past"
}
]
},
{
"phrase_key": "pass out",
"phrase": "pass out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pass_out_1",
"meaning_zh": "昏倒",
"example_en": "He passed out from the heat.",
"example_zh": "他熱到昏倒了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pass"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "pass out",
"kind": "base"
},
{
"form_key": "passes out",
"kind": "third"
},
{
"form_key": "passing out",
"kind": "ing"
},
{
"form_key": "passed out",
"kind": "past"
}
]
},
{
"phrase_key": "pay off",
"phrase": "pay off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pay_off_1",
"meaning_zh": "得到回報；還清",
"example_en": "All that practice finally paid off.",
"example_zh": "那些練習終於有回報了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pay"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "pay off",
"kind": "base"
},
{
"form_key": "pays off",
"kind": "third"
},
{
"form_key": "paying off",
"kind": "ing"
},
{
"form_key": "paid off",
"kind": "past"
}
]
},
{
"phrase_key": "pop up",
"phrase": "pop up",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "pop_up_1",
"meaning_zh": "突然出現",
"example_en": "An ad popped up on my screen.",
"example_zh": "我的螢幕上突然跳出廣告。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pop"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "pop up",
"kind": "base"
},
{
"form_key": "pops up",
"kind": "third"
},
{
"form_key": "popping up",
"kind": "ing"
},
{
"form_key": "popped up",
"kind": "past"
}
]
},
{
"phrase_key": "pull over",
"phrase": "pull over",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pull_over_1",
"meaning_zh": "靠邊停車",
"example_en": "The police told him to pull over.",
"example_zh": "警察叫他靠邊停車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pull"
},
{
"seq": 2,
"role": "particle",
"text": "over"
}
],
"forms": [
{
"form_key": "pull over",
"kind": "base"
},
{
"form_key": "pulls over",
"kind": "third"
},
{
"form_key": "pulling over",
"kind": "ing"
},
{
"form_key": "pulled over",
"kind": "past"
}
]
},
{
"phrase_key": "run out",
"phrase": "run out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "run_out_1",
"meaning_zh": "用完；到期",
"example_en": "Time is running out.",
"example_zh": "時間快到了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "run"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "run out",
"kind": "base"
},
{
"form_key": "runs out",
"kind": "third"
},
{
"form_key": "running out",
"kind": "ing"
},
{
"form_key": "ran out",
"kind": "past"
}
]
},
{
"phrase_key": "set in",
"phrase": "set in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "set_in_1",
"meaning_zh": "（季節等）來臨",
"example_en": "Winter has set in.",
"example_zh": "冬天已經來了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "set"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "set in",
"kind": "base"
},
{
"form_key": "sets in",
"kind": "third"
},
{
"form_key": "setting in",
"kind": "ing"
}
]
},
{
"phrase_key": "set off",
"phrase": "set off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "set_off_1",
"meaning_zh": "出發；引爆",
"example_en": "We set off at dawn.",
"example_zh": "我們天一亮就出發。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "set"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "set off",
"kind": "base"
},
{
"form_key": "sets off",
"kind": "third"
},
{
"form_key": "setting off",
"kind": "ing"
}
]
},
{
"phrase_key": "settle down",
"phrase": "settle down",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "settle_down_1",
"meaning_zh": "定居；安頓",
"example_en": "He wants to settle down in Taipei.",
"example_zh": "他想在台北定居。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "settle"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "settle down",
"kind": "base"
},
{
"form_key": "settles down",
"kind": "third"
},
{
"form_key": "settling down",
"kind": "ing"
},
{
"form_key": "settled down",
"kind": "past"
}
]
},
{
"phrase_key": "shut up",
"phrase": "shut up",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "shut_up_1",
"meaning_zh": "閉嘴",
"example_en": "He told the barking dog to shut up.",
"example_zh": "他叫那隻狂吠的狗閉嘴。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "shut"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "shut up",
"kind": "base"
},
{
"form_key": "shuts up",
"kind": "third"
},
{
"form_key": "shutting up",
"kind": "ing"
}
]
},
{
"phrase_key": "sign in",
"phrase": "sign in",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "sign_in_1",
"meaning_zh": "簽到；登入",
"example_en": "Visitors must sign in at the desk.",
"example_zh": "訪客必須在櫃台簽到。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "sign"
},
{
"seq": 2,
"role": "particle",
"text": "in"
}
],
"forms": [
{
"form_key": "sign in",
"kind": "base"
},
{
"form_key": "signs in",
"kind": "third"
},
{
"form_key": "signing in",
"kind": "ing"
},
{
"form_key": "signed in",
"kind": "past"
}
]
},
{
"phrase_key": "sign up",
"phrase": "sign up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "sign_up_1",
"meaning_zh": "報名",
"example_en": "I signed up for a cooking class.",
"example_zh": "我報名了一堂烹飪課。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "sign"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "sign up",
"kind": "base"
},
{
"form_key": "signs up",
"kind": "third"
},
{
"form_key": "signing up",
"kind": "ing"
},
{
"form_key": "signed up",
"kind": "past"
}
]
},
{
"phrase_key": "sit down",
"phrase": "sit down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "sit_down_1",
"meaning_zh": "坐下",
"example_en": "Please sit down.",
"example_zh": "請坐下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "sit"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "sit down",
"kind": "base"
},
{
"form_key": "sits down",
"kind": "third"
},
{
"form_key": "sitting down",
"kind": "ing"
},
{
"form_key": "sat down",
"kind": "past"
}
]
},
{
"phrase_key": "slip away",
"phrase": "slip away",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "slip_away_1",
"meaning_zh": "溜走",
"example_en": "He slipped away before the party ended.",
"example_zh": "他在派對結束前就溜走了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "slip"
},
{
"seq": 2,
"role": "particle",
"text": "away"
}
],
"forms": [
{
"form_key": "slip away",
"kind": "base"
},
{
"form_key": "slips away",
"kind": "third"
},
{
"form_key": "slipping away",
"kind": "ing"
},
{
"form_key": "slipped away",
"kind": "past"
}
]
},
{
"phrase_key": "speak up",
"phrase": "speak up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "speak_up_1",
"meaning_zh": "大聲說；發聲",
"example_en": "Could you speak up a little?",
"example_zh": "你可以講大聲一點嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "speak"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "speak up",
"kind": "base"
},
{
"form_key": "speaks up",
"kind": "third"
},
{
"form_key": "speaking up",
"kind": "ing"
},
{
"form_key": "spoke up",
"kind": "past"
},
{
"form_key": "spoken up",
"kind": "past"
}
]
},
{
"phrase_key": "stand out",
"phrase": "stand out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "stand_out_1",
"meaning_zh": "突出",
"example_en": "Her red coat makes her stand out.",
"example_zh": "她的紅外套讓她很顯眼。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stand"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "stand out",
"kind": "base"
},
{
"form_key": "stands out",
"kind": "third"
},
{
"form_key": "standing out",
"kind": "ing"
},
{
"form_key": "stood out",
"kind": "past"
}
]
},
{
"phrase_key": "stand up",
"phrase": "stand up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "stand_up_1",
"meaning_zh": "站起來",
"example_en": "Everyone stood up when the judge entered.",
"example_zh": "法官進來時所有人都站了起來。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stand"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "stand up",
"kind": "base"
},
{
"form_key": "stands up",
"kind": "third"
},
{
"form_key": "standing up",
"kind": "ing"
},
{
"form_key": "stood up",
"kind": "past"
}
]
},
{
"phrase_key": "stay up",
"phrase": "stay up",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "stay_up_1",
"meaning_zh": "熬夜",
"example_en": "I stayed up late to study.",
"example_zh": "我熬夜讀書。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stay"
},
{
"seq": 2,
"role": "particle",
"text": "up"
}
],
"forms": [
{
"form_key": "stay up",
"kind": "base"
},
{
"form_key": "stays up",
"kind": "third"
},
{
"form_key": "staying up",
"kind": "ing"
},
{
"form_key": "stayed up",
"kind": "past"
}
]
},
{
"phrase_key": "step aside",
"phrase": "step aside",
"type": "phrasal_verb",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "step_aside_1",
"meaning_zh": "讓開",
"example_en": "Please step aside and let them pass.",
"example_zh": "請讓開讓他們過去。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "step"
},
{
"seq": 2,
"role": "particle",
"text": "aside"
}
],
"forms": [
{
"form_key": "step aside",
"kind": "base"
},
{
"form_key": "steps aside",
"kind": "third"
},
{
"form_key": "stepping aside",
"kind": "ing"
},
{
"form_key": "stepped aside",
"kind": "past"
}
]
},
{
"phrase_key": "step down",
"phrase": "step down",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "step_down_1",
"meaning_zh": "下台",
"example_en": "The president will step down next year.",
"example_zh": "總統明年會下台。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "step"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "step down",
"kind": "base"
},
{
"form_key": "steps down",
"kind": "third"
},
{
"form_key": "stepping down",
"kind": "ing"
},
{
"form_key": "stepped down",
"kind": "past"
}
]
},
{
"phrase_key": "stick around",
"phrase": "stick around",
"type": "phrasal_verb",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "stick_around_1",
"meaning_zh": "留下來",
"example_en": "Stick around after class if you have questions.",
"example_zh": "有問題的話下課後留一下。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stick"
},
{
"seq": 2,
"role": "particle",
"text": "around"
}
],
"forms": [
{
"form_key": "stick around",
"kind": "base"
},
{
"form_key": "sticks around",
"kind": "third"
},
{
"form_key": "sticking around",
"kind": "ing"
},
{
"form_key": "stuck around",
"kind": "past"
}
]
},
{
"phrase_key": "take place",
"phrase": "take place",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_place_1",
"meaning_zh": "發生",
"example_en": "The wedding will take place in June.",
"example_zh": "婚禮會在六月舉行。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "particle",
"text": "place"
}
],
"forms": [
{
"form_key": "take place",
"kind": "base"
},
{
"form_key": "takes place",
"kind": "third"
},
{
"form_key": "taking place",
"kind": "ing"
},
{
"form_key": "took place",
"kind": "past"
},
{
"form_key": "taken place",
"kind": "past"
}
]
},
{
"phrase_key": "turn around",
"phrase": "turn around",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "turn_around_1",
"meaning_zh": "轉身；好轉",
"example_en": "He turned around and smiled.",
"example_zh": "他轉過身來笑了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "turn"
},
{
"seq": 2,
"role": "particle",
"text": "around"
}
],
"forms": [
{
"form_key": "turn around",
"kind": "base"
},
{
"form_key": "turns around",
"kind": "third"
},
{
"form_key": "turning around",
"kind": "ing"
},
{
"form_key": "turned around",
"kind": "past"
}
]
},
{
"phrase_key": "turn out",
"phrase": "turn out",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "turn_out_1",
"meaning_zh": "結果是",
"example_en": "The rumor turned out to be true.",
"example_zh": "結果那個傳言是真的。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "turn"
},
{
"seq": 2,
"role": "particle",
"text": "out"
}
],
"forms": [
{
"form_key": "turn out",
"kind": "base"
},
{
"form_key": "turns out",
"kind": "third"
},
{
"form_key": "turning out",
"kind": "ing"
},
{
"form_key": "turned out",
"kind": "past"
}
]
},
{
"phrase_key": "wear off",
"phrase": "wear off",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "wear_off_1",
"meaning_zh": "逐漸消退",
"example_en": "The medicine will wear off in four hours.",
"example_zh": "藥效四小時後會消退。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wear"
},
{
"seq": 2,
"role": "particle",
"text": "off"
}
],
"forms": [
{
"form_key": "wear off",
"kind": "base"
},
{
"form_key": "wears off",
"kind": "third"
},
{
"form_key": "wearing off",
"kind": "ing"
},
{
"form_key": "wore off",
"kind": "past"
},
{
"form_key": "worn off",
"kind": "past"
}
]
},
{
"phrase_key": "wind down",
"phrase": "wind down",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "wind_down_1",
"meaning_zh": "放鬆；逐漸結束",
"example_en": "I read to wind down before bed.",
"example_zh": "我睡前會看書放鬆。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wind"
},
{
"seq": 2,
"role": "particle",
"text": "down"
}
],
"forms": [
{
"form_key": "wind down",
"kind": "base"
},
{
"form_key": "winds down",
"kind": "third"
},
{
"form_key": "winding down",
"kind": "ing"
},
{
"form_key": "wound down",
"kind": "past"
}
]
},
{
"phrase_key": "work together",
"phrase": "work together",
"type": "phrasal_verb",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "work_together_1",
"meaning_zh": "合作",
"example_en": "We work together on every project.",
"example_zh": "我們每個案子都一起合作。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "work"
},
{
"seq": 2,
"role": "particle",
"text": "together"
}
],
"forms": [
{
"form_key": "work together",
"kind": "base"
},
{
"form_key": "works together",
"kind": "third"
},
{
"form_key": "working together",
"kind": "ing"
},
{
"form_key": "worked together",
"kind": "past"
}
]
},
{
"phrase_key": "add to",
"phrase": "add to",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "add_to_1",
"meaning_zh": "增添",
"example_en": "Music can add to the fun.",
"example_zh": "音樂可以增添樂趣。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "add"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "add to",
"kind": "base"
},
{
"form_key": "adds to",
"kind": "third"
},
{
"form_key": "adding to",
"kind": "ing"
},
{
"form_key": "added to",
"kind": "past"
}
]
},
{
"phrase_key": "adapt to",
"phrase": "adapt to",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "adapt_to_1",
"meaning_zh": "適應",
"example_en": "Children adapt to change quickly.",
"example_zh": "小孩很快就能適應改變。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "adapt"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "adapt to",
"kind": "base"
},
{
"form_key": "adapts to",
"kind": "third"
},
{
"form_key": "adapting to",
"kind": "ing"
},
{
"form_key": "adapted to",
"kind": "past"
}
]
},
{
"phrase_key": "adjust to",
"phrase": "adjust to",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "adjust_to_1",
"meaning_zh": "調適",
"example_en": "It took me a month to adjust to the job.",
"example_zh": "我花了一個月才適應這份工作。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "adjust"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "adjust to",
"kind": "base"
},
{
"form_key": "adjusts to",
"kind": "third"
},
{
"form_key": "adjusting to",
"kind": "ing"
},
{
"form_key": "adjusted to",
"kind": "past"
}
]
},
{
"phrase_key": "agree with",
"phrase": "agree with",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "agree_with_1",
"meaning_zh": "同意",
"example_en": "I agree with you.",
"example_zh": "我同意你。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "agree"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "agree with",
"kind": "base"
},
{
"form_key": "agrees with",
"kind": "third"
},
{
"form_key": "agreeing with",
"kind": "ing"
},
{
"form_key": "agreed with",
"kind": "past"
}
]
},
{
"phrase_key": "aim at",
"phrase": "aim at",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "aim_at_1",
"meaning_zh": "瞄準；目標是",
"example_en": "The course is aimed at beginners.",
"example_zh": "這門課是針對初學者設計的。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "aim"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "aim at",
"kind": "base"
},
{
"form_key": "aims at",
"kind": "third"
},
{
"form_key": "aiming at",
"kind": "ing"
},
{
"form_key": "aimed at",
"kind": "past"
}
]
},
{
"phrase_key": "apologize for",
"phrase": "apologize for",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "apologize_for_1",
"meaning_zh": "為…道歉",
"example_en": "He apologized for being late.",
"example_zh": "他為遲到道歉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "apologize"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "apologize for",
"kind": "base"
},
{
"form_key": "apologizes for",
"kind": "third"
},
{
"form_key": "apologizing for",
"kind": "ing"
},
{
"form_key": "apologized for",
"kind": "past"
}
]
},
{
"phrase_key": "apologize to",
"phrase": "apologize to",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "apologize_to_1",
"meaning_zh": "向…道歉",
"example_en": "You should apologize to your sister.",
"example_zh": "你應該向你妹妹道歉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "apologize"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "apologize to",
"kind": "base"
},
{
"form_key": "apologizes to",
"kind": "third"
},
{
"form_key": "apologizing to",
"kind": "ing"
},
{
"form_key": "apologized to",
"kind": "past"
}
]
},
{
"phrase_key": "apply to",
"phrase": "apply to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "apply_to_1",
"meaning_zh": "適用於",
"example_en": "These rules apply to everyone.",
"example_zh": "這些規則適用於所有人。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "apply"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "apply to",
"kind": "base"
},
{
"form_key": "applies to",
"kind": "third"
},
{
"form_key": "applying to",
"kind": "ing"
},
{
"form_key": "applied to",
"kind": "past"
}
]
},
{
"phrase_key": "approve of",
"phrase": "approve of",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "approve_of_1",
"meaning_zh": "贊成",
"example_en": "My parents don't approve of smoking.",
"example_zh": "我爸媽不贊成抽菸。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "approve"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "approve of",
"kind": "base"
},
{
"form_key": "approves of",
"kind": "third"
},
{
"form_key": "approving of",
"kind": "ing"
},
{
"form_key": "approved of",
"kind": "past"
}
]
},
{
"phrase_key": "argue with",
"phrase": "argue with",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "argue_with_1",
"meaning_zh": "與…爭論",
"example_en": "Don't argue with the referee.",
"example_zh": "不要跟裁判爭論。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "argue"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "argue with",
"kind": "base"
},
{
"form_key": "argues with",
"kind": "third"
},
{
"form_key": "arguing with",
"kind": "ing"
},
{
"form_key": "argued with",
"kind": "past"
}
]
},
{
"phrase_key": "arrive at",
"phrase": "arrive at",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "arrive_at_1",
"meaning_zh": "抵達",
"example_en": "We arrived at the station early.",
"example_zh": "我們很早就抵達車站。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "arrive"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "arrive at",
"kind": "base"
},
{
"form_key": "arrives at",
"kind": "third"
},
{
"form_key": "arriving at",
"kind": "ing"
},
{
"form_key": "arrived at",
"kind": "past"
}
]
},
{
"phrase_key": "arrive in",
"phrase": "arrive in",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "arrive_in_1",
"meaning_zh": "抵達（城市）",
"example_en": "They arrived in London last night.",
"example_zh": "他們昨晚抵達倫敦。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "arrive"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "arrive in",
"kind": "base"
},
{
"form_key": "arrives in",
"kind": "third"
},
{
"form_key": "arriving in",
"kind": "ing"
},
{
"form_key": "arrived in",
"kind": "past"
}
]
},
{
"phrase_key": "ask for",
"phrase": "ask for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "ask_for_1",
"meaning_zh": "要求",
"example_en": "He asked for a glass of water.",
"example_zh": "他要了一杯水。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "ask"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "ask for",
"kind": "base"
},
{
"form_key": "asks for",
"kind": "third"
},
{
"form_key": "asking for",
"kind": "ing"
},
{
"form_key": "asked for",
"kind": "past"
}
]
},
{
"phrase_key": "attend to",
"phrase": "attend to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "attend_to_1",
"meaning_zh": "處理；照料",
"example_en": "A nurse will attend to you shortly.",
"example_zh": "護理師馬上會來照料你。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "attend"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "attend to",
"kind": "base"
},
{
"form_key": "attends to",
"kind": "third"
},
{
"form_key": "attending to",
"kind": "ing"
},
{
"form_key": "attended to",
"kind": "past"
}
]
},
{
"phrase_key": "believe in",
"phrase": "believe in",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "believe_in_1",
"meaning_zh": "相信",
"example_en": "I believe in hard work.",
"example_zh": "我相信努力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "believe"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "believe in",
"kind": "base"
},
{
"form_key": "believes in",
"kind": "third"
},
{
"form_key": "believing in",
"kind": "ing"
},
{
"form_key": "believed in",
"kind": "past"
}
]
},
{
"phrase_key": "benefit from",
"phrase": "benefit from",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "benefit_from_1",
"meaning_zh": "從…受益",
"example_en": "Students benefit from small classes.",
"example_zh": "學生從小班教學中受益。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "benefit"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "benefit from",
"kind": "base"
},
{
"form_key": "benefits from",
"kind": "third"
},
{
"form_key": "benefiting from",
"kind": "ing"
},
{
"form_key": "benefited from",
"kind": "past"
}
]
},
{
"phrase_key": "blame for",
"phrase": "blame for",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "blame_for_1",
"meaning_zh": "責怪",
"example_en": "Who is to blame for this mess?",
"example_zh": "這團亂要怪誰？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "blame"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "blame for",
"kind": "base"
},
{
"form_key": "blames for",
"kind": "third"
},
{
"form_key": "blaming for",
"kind": "ing"
},
{
"form_key": "blamed for",
"kind": "past"
}
]
},
{
"phrase_key": "boast about",
"phrase": "boast about",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "boast_about_1",
"meaning_zh": "吹噓",
"example_en": "He always boasts about his grades.",
"example_zh": "他總是吹噓自己的成績。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "boast"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "boast about",
"kind": "base"
},
{
"form_key": "boasts about",
"kind": "third"
},
{
"form_key": "boasting about",
"kind": "ing"
},
{
"form_key": "boasted about",
"kind": "past"
}
]
},
{
"phrase_key": "borrow from",
"phrase": "borrow from",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "borrow_from_1",
"meaning_zh": "向…借",
"example_en": "English borrows from many languages.",
"example_zh": "英文從許多語言借字。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "borrow"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "borrow from",
"kind": "base"
},
{
"form_key": "borrows from",
"kind": "third"
},
{
"form_key": "borrowing from",
"kind": "ing"
},
{
"form_key": "borrowed from",
"kind": "past"
}
]
},
{
"phrase_key": "care about",
"phrase": "care about",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "care_about_1",
"meaning_zh": "在乎",
"example_en": "I care about my friends.",
"example_zh": "我在乎我的朋友。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "care"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "care about",
"kind": "base"
},
{
"form_key": "cares about",
"kind": "third"
},
{
"form_key": "caring about",
"kind": "ing"
},
{
"form_key": "cared about",
"kind": "past"
}
]
},
{
"phrase_key": "care for",
"phrase": "care for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "care_for_1",
"meaning_zh": "照顧；喜歡",
"example_en": "She cares for her elderly mother.",
"example_zh": "她照顧年邁的母親。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "care"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "care for",
"kind": "base"
},
{
"form_key": "cares for",
"kind": "third"
},
{
"form_key": "caring for",
"kind": "ing"
},
{
"form_key": "cared for",
"kind": "past"
}
]
},
{
"phrase_key": "choose between",
"phrase": "choose between",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "choose_between_1",
"meaning_zh": "在…之間選",
"example_en": "You must choose between the two jobs.",
"example_zh": "你必須在兩份工作之間做選擇。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "choose"
},
{
"seq": 2,
"role": "preposition",
"text": "between"
}
],
"forms": [
{
"form_key": "choose between",
"kind": "base"
},
{
"form_key": "chooses between",
"kind": "third"
},
{
"form_key": "choosing between",
"kind": "ing"
},
{
"form_key": "choosed between",
"kind": "past"
}
]
},
{
"phrase_key": "come across",
"phrase": "come across",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_across_1",
"meaning_zh": "偶然遇到",
"example_en": "I came across an old photo today.",
"example_zh": "我今天偶然看到一張老照片。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "preposition",
"text": "across"
}
],
"forms": [
{
"form_key": "come across",
"kind": "base"
},
{
"form_key": "comes across",
"kind": "third"
},
{
"form_key": "coming across",
"kind": "ing"
},
{
"form_key": "came across",
"kind": "past"
}
]
},
{
"phrase_key": "come from",
"phrase": "come from",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "come_from_1",
"meaning_zh": "來自",
"example_en": "Where do you come from?",
"example_zh": "你來自哪裡？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "come from",
"kind": "base"
},
{
"form_key": "comes from",
"kind": "third"
},
{
"form_key": "coming from",
"kind": "ing"
},
{
"form_key": "came from",
"kind": "past"
}
]
},
{
"phrase_key": "comment on",
"phrase": "comment on",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "comment_on_1",
"meaning_zh": "評論",
"example_en": "He refused to comment on the news.",
"example_zh": "他拒絕評論這則新聞。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "comment"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "comment on",
"kind": "base"
},
{
"form_key": "comments on",
"kind": "third"
},
{
"form_key": "commenting on",
"kind": "ing"
},
{
"form_key": "commented on",
"kind": "past"
}
]
},
{
"phrase_key": "communicate with",
"phrase": "communicate with",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "communicate_with_1",
"meaning_zh": "與…溝通",
"example_en": "We communicate with them by email.",
"example_zh": "我們用電子郵件跟他們溝通。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "communicate"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "communicate with",
"kind": "base"
},
{
"form_key": "communicates with",
"kind": "third"
},
{
"form_key": "communicating with",
"kind": "ing"
},
{
"form_key": "communicated with",
"kind": "past"
}
]
},
{
"phrase_key": "compare with",
"phrase": "compare with",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "compare_with_1",
"meaning_zh": "與…比較",
"example_en": "Nothing can compare with home cooking.",
"example_zh": "什麼都比不上家常菜。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "compare"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "compare with",
"kind": "base"
},
{
"form_key": "compares with",
"kind": "third"
},
{
"form_key": "comparing with",
"kind": "ing"
},
{
"form_key": "compared with",
"kind": "past"
}
]
},
{
"phrase_key": "compete with",
"phrase": "compete with",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "compete_with_1",
"meaning_zh": "與…競爭",
"example_en": "Small shops can't compete with big stores.",
"example_zh": "小店沒辦法跟大賣場競爭。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "compete"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "compete with",
"kind": "base"
},
{
"form_key": "competes with",
"kind": "third"
},
{
"form_key": "competing with",
"kind": "ing"
},
{
"form_key": "competed with",
"kind": "past"
}
]
},
{
"phrase_key": "complain about",
"phrase": "complain about",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "complain_about_1",
"meaning_zh": "抱怨",
"example_en": "They complained about the noise.",
"example_zh": "他們抱怨噪音。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "complain"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "complain about",
"kind": "base"
},
{
"form_key": "complains about",
"kind": "third"
},
{
"form_key": "complaining about",
"kind": "ing"
},
{
"form_key": "complained about",
"kind": "past"
}
]
},
{
"phrase_key": "concentrate on",
"phrase": "concentrate on",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "concentrate_on_1",
"meaning_zh": "專心於",
"example_en": "I can't concentrate on my work.",
"example_zh": "我沒辦法專心工作。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "concentrate"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "concentrate on",
"kind": "base"
},
{
"form_key": "concentrates on",
"kind": "third"
},
{
"form_key": "concentrating on",
"kind": "ing"
},
{
"form_key": "concentrated on",
"kind": "past"
}
]
},
{
"phrase_key": "contribute to",
"phrase": "contribute to",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "contribute_to_1",
"meaning_zh": "貢獻；促成",
"example_en": "Exercise contributes to good health.",
"example_zh": "運動有助於健康。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "contribute"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "contribute to",
"kind": "base"
},
{
"form_key": "contributes to",
"kind": "third"
},
{
"form_key": "contributing to",
"kind": "ing"
},
{
"form_key": "contributed to",
"kind": "past"
}
]
},
{
"phrase_key": "cope with",
"phrase": "cope with",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "cope_with_1",
"meaning_zh": "應付",
"example_en": "She learned to cope with stress.",
"example_zh": "她學會了應付壓力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "cope"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "cope with",
"kind": "base"
},
{
"form_key": "copes with",
"kind": "third"
},
{
"form_key": "coping with",
"kind": "ing"
},
{
"form_key": "coped with",
"kind": "past"
}
]
},
{
"phrase_key": "count on",
"phrase": "count on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "count_on_1",
"meaning_zh": "依靠",
"example_en": "You can count on me.",
"example_zh": "你可以靠我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "count"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "count on",
"kind": "base"
},
{
"form_key": "counts on",
"kind": "third"
},
{
"form_key": "counting on",
"kind": "ing"
},
{
"form_key": "counted on",
"kind": "past"
}
]
},
{
"phrase_key": "decide on",
"phrase": "decide on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "decide_on_1",
"meaning_zh": "選定",
"example_en": "Have you decided on a name?",
"example_zh": "你選定名字了嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "decide"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "decide on",
"kind": "base"
},
{
"form_key": "decides on",
"kind": "third"
},
{
"form_key": "deciding on",
"kind": "ing"
},
{
"form_key": "decided on",
"kind": "past"
}
]
},
{
"phrase_key": "die of",
"phrase": "die of",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "die_of_1",
"meaning_zh": "死於",
"example_en": "The plant died of cold.",
"example_zh": "那株植物冷死了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "die"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "die of",
"kind": "base"
},
{
"form_key": "dies of",
"kind": "third"
},
{
"form_key": "dying of",
"kind": "ing"
},
{
"form_key": "died of",
"kind": "past"
}
]
},
{
"phrase_key": "differ from",
"phrase": "differ from",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "differ_from_1",
"meaning_zh": "不同於",
"example_en": "His opinion differs from mine.",
"example_zh": "他的意見跟我不同。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "differ"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "differ from",
"kind": "base"
},
{
"form_key": "differs from",
"kind": "third"
},
{
"form_key": "differing from",
"kind": "ing"
},
{
"form_key": "differed from",
"kind": "past"
}
]
},
{
"phrase_key": "dream of",
"phrase": "dream of",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "dream_of_1",
"meaning_zh": "夢想",
"example_en": "I dream of traveling the world.",
"example_zh": "我夢想環遊世界。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "dream"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "dream of",
"kind": "base"
},
{
"form_key": "dreams of",
"kind": "third"
},
{
"form_key": "dreaming of",
"kind": "ing"
},
{
"form_key": "dreamed of",
"kind": "past"
}
]
},
{
"phrase_key": "get through",
"phrase": "get through",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_through_1",
"meaning_zh": "度過",
"example_en": "We will get through this together.",
"example_zh": "我們會一起度過的。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "preposition",
"text": "through"
}
],
"forms": [
{
"form_key": "get through",
"kind": "base"
},
{
"form_key": "gets through",
"kind": "third"
},
{
"form_key": "getting through",
"kind": "ing"
},
{
"form_key": "got through",
"kind": "past"
},
{
"form_key": "gotten through",
"kind": "past"
}
]
},
{
"phrase_key": "go after",
"phrase": "go after",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_after_1",
"meaning_zh": "追求",
"example_en": "You should go after your dreams.",
"example_zh": "你應該追求你的夢想。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "preposition",
"text": "after"
}
],
"forms": [
{
"form_key": "go after",
"kind": "base"
},
{
"form_key": "goes after",
"kind": "third"
},
{
"form_key": "going after",
"kind": "ing"
},
{
"form_key": "went after",
"kind": "past"
},
{
"form_key": "gone after",
"kind": "past"
}
]
},
{
"phrase_key": "graduate from",
"phrase": "graduate from",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "graduate_from_1",
"meaning_zh": "畢業於",
"example_en": "She will graduate from college in June.",
"example_zh": "她六月會從大學畢業。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "graduate"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "graduate from",
"kind": "base"
},
{
"form_key": "graduates from",
"kind": "third"
},
{
"form_key": "graduating from",
"kind": "ing"
},
{
"form_key": "graduated from",
"kind": "past"
}
]
},
{
"phrase_key": "happen to",
"phrase": "happen to",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "happen_to_1",
"meaning_zh": "發生在",
"example_en": "What happened to your arm?",
"example_zh": "你的手臂怎麼了？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "happen"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "happen to",
"kind": "base"
},
{
"form_key": "happens to",
"kind": "third"
},
{
"form_key": "happening to",
"kind": "ing"
},
{
"form_key": "happened to",
"kind": "past"
}
]
},
{
"phrase_key": "hear about",
"phrase": "hear about",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hear_about_1",
"meaning_zh": "聽說",
"example_en": "Did you hear about the fire?",
"example_zh": "你聽說那場火災了嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hear"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "hear about",
"kind": "base"
},
{
"form_key": "hears about",
"kind": "third"
},
{
"form_key": "hearing about",
"kind": "ing"
},
{
"form_key": "heard about",
"kind": "past"
}
]
},
{
"phrase_key": "hear from",
"phrase": "hear from",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hear_from_1",
"meaning_zh": "收到…的消息",
"example_en": "I haven't heard from him in months.",
"example_zh": "我好幾個月沒有他的消息了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hear"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "hear from",
"kind": "base"
},
{
"form_key": "hears from",
"kind": "third"
},
{
"form_key": "hearing from",
"kind": "ing"
},
{
"form_key": "heard from",
"kind": "past"
}
]
},
{
"phrase_key": "hear of",
"phrase": "hear of",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hear_of_1",
"meaning_zh": "聽過",
"example_en": "I have never heard of that band.",
"example_zh": "我從沒聽過那個樂團。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hear"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "hear of",
"kind": "base"
},
{
"form_key": "hears of",
"kind": "third"
},
{
"form_key": "hearing of",
"kind": "ing"
},
{
"form_key": "heard of",
"kind": "past"
}
]
},
{
"phrase_key": "hope for",
"phrase": "hope for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "hope_for_1",
"meaning_zh": "期盼",
"example_en": "We hope for good weather tomorrow.",
"example_zh": "我們期盼明天天氣好。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "hope"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "hope for",
"kind": "base"
},
{
"form_key": "hopes for",
"kind": "third"
},
{
"form_key": "hoping for",
"kind": "ing"
},
{
"form_key": "hoped for",
"kind": "past"
}
]
},
{
"phrase_key": "insist on",
"phrase": "insist on",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "insist_on_1",
"meaning_zh": "堅持",
"example_en": "He insisted on paying.",
"example_zh": "他堅持要付錢。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "insist"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "insist on",
"kind": "base"
},
{
"form_key": "insists on",
"kind": "third"
},
{
"form_key": "insisting on",
"kind": "ing"
},
{
"form_key": "insisted on",
"kind": "past"
}
]
},
{
"phrase_key": "interfere with",
"phrase": "interfere with",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "interfere_with_1",
"meaning_zh": "妨礙",
"example_en": "Noise can interfere with sleep.",
"example_zh": "噪音會妨礙睡眠。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "interfere"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "interfere with",
"kind": "base"
},
{
"form_key": "interferes with",
"kind": "third"
},
{
"form_key": "interfering with",
"kind": "ing"
},
{
"form_key": "interfered with",
"kind": "past"
}
]
},
{
"phrase_key": "invest in",
"phrase": "invest in",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "invest_in_1",
"meaning_zh": "投資",
"example_en": "They invest in solar energy.",
"example_zh": "他們投資太陽能。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "invest"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "invest in",
"kind": "base"
},
{
"form_key": "invests in",
"kind": "third"
},
{
"form_key": "investing in",
"kind": "ing"
},
{
"form_key": "invested in",
"kind": "past"
}
]
},
{
"phrase_key": "know about",
"phrase": "know about",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "know_about_1",
"meaning_zh": "知道",
"example_en": "I didn't know about the meeting.",
"example_zh": "我不知道有這場會議。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "know"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "know about",
"kind": "base"
},
{
"form_key": "knows about",
"kind": "third"
},
{
"form_key": "knowing about",
"kind": "ing"
},
{
"form_key": "knew about",
"kind": "past"
},
{
"form_key": "known about",
"kind": "past"
}
]
},
{
"phrase_key": "laugh at",
"phrase": "laugh at",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "laugh_at_1",
"meaning_zh": "嘲笑",
"example_en": "Don't laugh at my drawing.",
"example_zh": "不要笑我的畫。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "laugh"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "laugh at",
"kind": "base"
},
{
"form_key": "laughs at",
"kind": "third"
},
{
"form_key": "laughing at",
"kind": "ing"
},
{
"form_key": "laughed at",
"kind": "past"
}
]
},
{
"phrase_key": "lean on",
"phrase": "lean on",
"type": "verb_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "lean_on_1",
"meaning_zh": "倚靠",
"example_en": "You can lean on me.",
"example_zh": "你可以靠著我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lean"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "lean on",
"kind": "base"
},
{
"form_key": "leans on",
"kind": "third"
},
{
"form_key": "leaning on",
"kind": "ing"
},
{
"form_key": "leaned on",
"kind": "past"
}
]
},
{
"phrase_key": "listen to",
"phrase": "listen to",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "listen_to_1",
"meaning_zh": "聽",
"example_en": "I listen to music on the bus.",
"example_zh": "我在公車上聽音樂。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "listen"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "listen to",
"kind": "base"
},
{
"form_key": "listens to",
"kind": "third"
},
{
"form_key": "listening to",
"kind": "ing"
},
{
"form_key": "listened to",
"kind": "past"
}
]
},
{
"phrase_key": "live on",
"phrase": "live on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "live_on_1",
"meaning_zh": "靠…維生",
"example_en": "They live on rice and fish.",
"example_zh": "他們靠米和魚維生。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "live"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "live on",
"kind": "base"
},
{
"form_key": "lives on",
"kind": "third"
},
{
"form_key": "living on",
"kind": "ing"
},
{
"form_key": "lived on",
"kind": "past"
}
]
},
{
"phrase_key": "long for",
"phrase": "long for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "long_for_1",
"meaning_zh": "渴望",
"example_en": "I long for a quiet weekend.",
"example_zh": "我好想要一個安靜的週末。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "long"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "long for",
"kind": "base"
},
{
"form_key": "longs for",
"kind": "third"
},
{
"form_key": "longing for",
"kind": "ing"
},
{
"form_key": "longed for",
"kind": "past"
}
]
},
{
"phrase_key": "look at",
"phrase": "look at",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "look_at_1",
"meaning_zh": "看",
"example_en": "Look at the stars.",
"example_zh": "看那些星星。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "look at",
"kind": "base"
},
{
"form_key": "looks at",
"kind": "third"
},
{
"form_key": "looking at",
"kind": "ing"
},
{
"form_key": "looked at",
"kind": "past"
}
]
},
{
"phrase_key": "look into",
"phrase": "look into",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "look_into_1",
"meaning_zh": "調查",
"example_en": "The police will look into the case.",
"example_zh": "警方會調查這個案子。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "preposition",
"text": "into"
}
],
"forms": [
{
"form_key": "look into",
"kind": "base"
},
{
"form_key": "looks into",
"kind": "third"
},
{
"form_key": "looking into",
"kind": "ing"
},
{
"form_key": "looked into",
"kind": "past"
}
]
},
{
"phrase_key": "look like",
"phrase": "look like",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "look_like_1",
"meaning_zh": "看起來像",
"example_en": "You look like your father.",
"example_zh": "你長得像你爸。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "look"
},
{
"seq": 2,
"role": "preposition",
"text": "like"
}
],
"forms": [
{
"form_key": "look like",
"kind": "base"
},
{
"form_key": "looks like",
"kind": "third"
},
{
"form_key": "looking like",
"kind": "ing"
},
{
"form_key": "looked like",
"kind": "past"
}
]
},
{
"phrase_key": "object to",
"phrase": "object to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "object_to_1",
"meaning_zh": "反對",
"example_en": "Many residents object to the plan.",
"example_zh": "許多居民反對這個計畫。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "object"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "object to",
"kind": "base"
},
{
"form_key": "objects to",
"kind": "third"
},
{
"form_key": "objecting to",
"kind": "ing"
},
{
"form_key": "objected to",
"kind": "past"
}
]
},
{
"phrase_key": "pay for",
"phrase": "pay for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pay_for_1",
"meaning_zh": "付錢買",
"example_en": "I will pay for lunch.",
"example_zh": "午餐我付。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pay"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "pay for",
"kind": "base"
},
{
"form_key": "pays for",
"kind": "third"
},
{
"form_key": "paying for",
"kind": "ing"
},
{
"form_key": "paid for",
"kind": "past"
}
]
},
{
"phrase_key": "pick on",
"phrase": "pick on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pick_on_1",
"meaning_zh": "找…麻煩",
"example_en": "Stop picking on your brother.",
"example_zh": "不要一直找你弟麻煩。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pick"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "pick on",
"kind": "base"
},
{
"form_key": "picks on",
"kind": "third"
},
{
"form_key": "picking on",
"kind": "ing"
},
{
"form_key": "picked on",
"kind": "past"
}
]
},
{
"phrase_key": "point at",
"phrase": "point at",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "point_at_1",
"meaning_zh": "指著",
"example_en": "It is rude to point at people.",
"example_zh": "用手指著人很沒禮貌。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "point"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "point at",
"kind": "base"
},
{
"form_key": "points at",
"kind": "third"
},
{
"form_key": "pointing at",
"kind": "ing"
},
{
"form_key": "pointed at",
"kind": "past"
}
]
},
{
"phrase_key": "prepare for",
"phrase": "prepare for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "prepare_for_1",
"meaning_zh": "為…準備",
"example_en": "We need to prepare for the exam.",
"example_zh": "我們得為考試做準備。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "prepare"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "prepare for",
"kind": "base"
},
{
"form_key": "prepares for",
"kind": "third"
},
{
"form_key": "preparing for",
"kind": "ing"
},
{
"form_key": "prepared for",
"kind": "past"
}
]
},
{
"phrase_key": "protect from",
"phrase": "protect from",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "protect_from_1",
"meaning_zh": "保護…免於",
"example_en": "Sunscreen helps protect from sunburn.",
"example_zh": "防曬乳有助於防止曬傷。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "protect"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "protect from",
"kind": "base"
},
{
"form_key": "protects from",
"kind": "third"
},
{
"form_key": "protecting from",
"kind": "ing"
},
{
"form_key": "protected from",
"kind": "past"
}
]
},
{
"phrase_key": "react to",
"phrase": "react to",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "react_to_1",
"meaning_zh": "對…反應",
"example_en": "How did she react to the news?",
"example_zh": "她對這個消息有什麼反應？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "react"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "react to",
"kind": "base"
},
{
"form_key": "reacts to",
"kind": "third"
},
{
"form_key": "reacting to",
"kind": "ing"
},
{
"form_key": "reacted to",
"kind": "past"
}
]
},
{
"phrase_key": "recover from",
"phrase": "recover from",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "recover_from_1",
"meaning_zh": "從…復原",
"example_en": "He is recovering from surgery.",
"example_zh": "他正從手術中復原。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "recover"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "recover from",
"kind": "base"
},
{
"form_key": "recovers from",
"kind": "third"
},
{
"form_key": "recovering from",
"kind": "ing"
},
{
"form_key": "recovered from",
"kind": "past"
}
]
},
{
"phrase_key": "relate to",
"phrase": "relate to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "relate_to_1",
"meaning_zh": "與…有關",
"example_en": "The questions relate to chapter five.",
"example_zh": "這些題目跟第五章有關。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "relate"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "relate to",
"kind": "base"
},
{
"form_key": "relates to",
"kind": "third"
},
{
"form_key": "relating to",
"kind": "ing"
},
{
"form_key": "related to",
"kind": "past"
}
]
},
{
"phrase_key": "reply to",
"phrase": "reply to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "reply_to_1",
"meaning_zh": "回覆",
"example_en": "Please reply to my email.",
"example_zh": "請回覆我的信。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "reply"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "reply to",
"kind": "base"
},
{
"form_key": "replies to",
"kind": "third"
},
{
"form_key": "replying to",
"kind": "ing"
},
{
"form_key": "replied to",
"kind": "past"
}
]
},
{
"phrase_key": "resort to",
"phrase": "resort to",
"type": "verb_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "resort_to_1",
"meaning_zh": "訴諸",
"example_en": "They had to resort to force.",
"example_zh": "他們不得不訴諸武力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "resort"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "resort to",
"kind": "base"
},
{
"form_key": "resorts to",
"kind": "third"
},
{
"form_key": "resorting to",
"kind": "ing"
},
{
"form_key": "resorted to",
"kind": "past"
}
]
},
{
"phrase_key": "respond to",
"phrase": "respond to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "respond_to_1",
"meaning_zh": "回應",
"example_en": "She didn't respond to my message.",
"example_zh": "她沒有回我的訊息。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "respond"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "respond to",
"kind": "base"
},
{
"form_key": "responds to",
"kind": "third"
},
{
"form_key": "responding to",
"kind": "ing"
},
{
"form_key": "responded to",
"kind": "past"
}
]
},
{
"phrase_key": "result from",
"phrase": "result from",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "result_from_1",
"meaning_zh": "起因於",
"example_en": "Many illnesses result from stress.",
"example_zh": "許多疾病起因於壓力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "result"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "result from",
"kind": "base"
},
{
"form_key": "results from",
"kind": "third"
},
{
"form_key": "resulting from",
"kind": "ing"
},
{
"form_key": "resulted from",
"kind": "past"
}
]
},
{
"phrase_key": "run into",
"phrase": "run into",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "run_into_1",
"meaning_zh": "偶遇；撞上",
"example_en": "I ran into my teacher at the store.",
"example_zh": "我在店裡碰到我老師。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "run"
},
{
"seq": 2,
"role": "preposition",
"text": "into"
}
],
"forms": [
{
"form_key": "run into",
"kind": "base"
},
{
"form_key": "runs into",
"kind": "third"
},
{
"form_key": "running into",
"kind": "ing"
},
{
"form_key": "ran into",
"kind": "past"
}
]
},
{
"phrase_key": "search for",
"phrase": "search for",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "search_for_1",
"meaning_zh": "搜尋",
"example_en": "They searched for the missing child.",
"example_zh": "他們搜尋失蹤的孩子。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "search"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "search for",
"kind": "base"
},
{
"form_key": "searches for",
"kind": "third"
},
{
"form_key": "searching for",
"kind": "ing"
},
{
"form_key": "searched for",
"kind": "past"
}
]
},
{
"phrase_key": "see to",
"phrase": "see to",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "see_to_1",
"meaning_zh": "處理",
"example_en": "I will see to the tickets.",
"example_zh": "票的事我來處理。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "see"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "see to",
"kind": "base"
},
{
"form_key": "sees to",
"kind": "third"
},
{
"form_key": "seeing to",
"kind": "ing"
},
{
"form_key": "saw to",
"kind": "past"
},
{
"form_key": "seen to",
"kind": "past"
}
]
},
{
"phrase_key": "send for",
"phrase": "send for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "send_for_1",
"meaning_zh": "派人去請",
"example_en": "We should send for a doctor.",
"example_zh": "我們應該派人去請醫生。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "send"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "send for",
"kind": "base"
},
{
"form_key": "sends for",
"kind": "third"
},
{
"form_key": "sending for",
"kind": "ing"
},
{
"form_key": "sent for",
"kind": "past"
}
]
},
{
"phrase_key": "specialize in",
"phrase": "specialize in",
"type": "verb_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "specialize_in_1",
"meaning_zh": "專精於",
"example_en": "The restaurant specializes in seafood.",
"example_zh": "這家餐廳專做海鮮。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "specialize"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "specialize in",
"kind": "base"
},
{
"form_key": "specializes in",
"kind": "third"
},
{
"form_key": "specializing in",
"kind": "ing"
},
{
"form_key": "specialized in",
"kind": "past"
}
]
},
{
"phrase_key": "stand for",
"phrase": "stand for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "stand_for_1",
"meaning_zh": "代表",
"example_en": "What does UN stand for?",
"example_zh": "UN 代表什麼？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stand"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "stand for",
"kind": "base"
},
{
"form_key": "stands for",
"kind": "third"
},
{
"form_key": "standing for",
"kind": "ing"
},
{
"form_key": "stood for",
"kind": "past"
}
]
},
{
"phrase_key": "stick to",
"phrase": "stick to",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "stick_to_1",
"meaning_zh": "堅持；黏著",
"example_en": "Let's stick to the plan.",
"example_zh": "我們照原計畫走吧。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "stick"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "stick to",
"kind": "base"
},
{
"form_key": "sticks to",
"kind": "third"
},
{
"form_key": "sticking to",
"kind": "ing"
},
{
"form_key": "stuck to",
"kind": "past"
}
]
},
{
"phrase_key": "struggle with",
"phrase": "struggle with",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "struggle_with_1",
"meaning_zh": "與…搏鬥",
"example_en": "Many students struggle with math.",
"example_zh": "許多學生為數學所苦。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "struggle"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "struggle with",
"kind": "base"
},
{
"form_key": "struggles with",
"kind": "third"
},
{
"form_key": "struggling with",
"kind": "ing"
},
{
"form_key": "struggled with",
"kind": "past"
}
]
},
{
"phrase_key": "subscribe to",
"phrase": "subscribe to",
"type": "verb_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "subscribe_to_1",
"meaning_zh": "訂閱",
"example_en": "I subscribe to three channels.",
"example_zh": "我訂閱了三個頻道。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "subscribe"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "subscribe to",
"kind": "base"
},
{
"form_key": "subscribes to",
"kind": "third"
},
{
"form_key": "subscribing to",
"kind": "ing"
},
{
"form_key": "subscribed to",
"kind": "past"
}
]
},
{
"phrase_key": "succeed in",
"phrase": "succeed in",
"type": "verb_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "succeed_in_1",
"meaning_zh": "成功做到",
"example_en": "She succeeded in passing the test.",
"example_zh": "她成功通過了測驗。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "succeed"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "succeed in",
"kind": "base"
},
{
"form_key": "succeeds in",
"kind": "third"
},
{
"form_key": "succeeding in",
"kind": "ing"
},
{
"form_key": "succeeded in",
"kind": "past"
}
]
},
{
"phrase_key": "suffer from",
"phrase": "suffer from",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "suffer_from_1",
"meaning_zh": "受…之苦",
"example_en": "He suffers from back pain.",
"example_zh": "他飽受背痛之苦。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "suffer"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "suffer from",
"kind": "base"
},
{
"form_key": "suffers from",
"kind": "third"
},
{
"form_key": "suffering from",
"kind": "ing"
},
{
"form_key": "suffered from",
"kind": "past"
}
]
},
{
"phrase_key": "take after",
"phrase": "take after",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_after_1",
"meaning_zh": "長得像",
"example_en": "I take after my mother.",
"example_zh": "我長得像我媽。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "preposition",
"text": "after"
}
],
"forms": [
{
"form_key": "take after",
"kind": "base"
},
{
"form_key": "takes after",
"kind": "third"
},
{
"form_key": "taking after",
"kind": "ing"
},
{
"form_key": "took after",
"kind": "past"
},
{
"form_key": "taken after",
"kind": "past"
}
]
},
{
"phrase_key": "think about",
"phrase": "think about",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "think_about_1",
"meaning_zh": "思考",
"example_en": "Think about your answer.",
"example_zh": "想想你的答案。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "think"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "think about",
"kind": "base"
},
{
"form_key": "thinks about",
"kind": "third"
},
{
"form_key": "thinking about",
"kind": "ing"
},
{
"form_key": "thought about",
"kind": "past"
}
]
},
{
"phrase_key": "think of",
"phrase": "think of",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "think_of_1",
"meaning_zh": "想到",
"example_en": "I can't think of his name.",
"example_zh": "我想不起他的名字。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "think"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "think of",
"kind": "base"
},
{
"form_key": "thinks of",
"kind": "third"
},
{
"form_key": "thinking of",
"kind": "ing"
},
{
"form_key": "thought of",
"kind": "past"
}
]
},
{
"phrase_key": "wait for",
"phrase": "wait for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "wait_for_1",
"meaning_zh": "等待",
"example_en": "Wait for me at the gate.",
"example_zh": "在大門等我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wait"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "wait for",
"kind": "base"
},
{
"form_key": "waits for",
"kind": "third"
},
{
"form_key": "waiting for",
"kind": "ing"
},
{
"form_key": "waited for",
"kind": "past"
}
]
},
{
"phrase_key": "wait on",
"phrase": "wait on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "wait_on_1",
"meaning_zh": "服侍",
"example_en": "Two servers waited on our table.",
"example_zh": "兩位服務生招呼我們這桌。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "wait"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "wait on",
"kind": "base"
},
{
"form_key": "waits on",
"kind": "third"
},
{
"form_key": "waiting on",
"kind": "ing"
},
{
"form_key": "waited on",
"kind": "past"
}
]
},
{
"phrase_key": "warn of",
"phrase": "warn of",
"type": "verb_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "warn_of_1",
"meaning_zh": "警告",
"example_en": "Signs warn of falling rocks.",
"example_zh": "告示牌警告會有落石。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "warn"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "warn of",
"kind": "base"
},
{
"form_key": "warns of",
"kind": "third"
},
{
"form_key": "warning of",
"kind": "ing"
},
{
"form_key": "warned of",
"kind": "past"
}
]
},
{
"phrase_key": "work for",
"phrase": "work for",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "work_for_1",
"meaning_zh": "為…工作",
"example_en": "He works for a bank.",
"example_zh": "他在銀行工作。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "work"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "work for",
"kind": "base"
},
{
"form_key": "works for",
"kind": "third"
},
{
"form_key": "working for",
"kind": "ing"
},
{
"form_key": "worked for",
"kind": "past"
}
]
},
{
"phrase_key": "work on",
"phrase": "work on",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "work_on_1",
"meaning_zh": "從事；努力於",
"example_en": "I am working on a new app.",
"example_zh": "我正在做一個新的 App。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "work"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "work on",
"kind": "base"
},
{
"form_key": "works on",
"kind": "third"
},
{
"form_key": "working on",
"kind": "ing"
},
{
"form_key": "worked on",
"kind": "past"
}
]
},
{
"phrase_key": "worry about",
"phrase": "worry about",
"type": "verb_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "worry_about_1",
"meaning_zh": "擔心",
"example_en": "Don't worry about me.",
"example_zh": "不用擔心我。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "worry"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "worry about",
"kind": "base"
},
{
"form_key": "worries about",
"kind": "third"
},
{
"form_key": "worrying about",
"kind": "ing"
},
{
"form_key": "worried about",
"kind": "past"
}
]
},
{
"phrase_key": "be able to",
"phrase": "be able to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_able_to_1",
"meaning_zh": "能夠",
"example_en": "I am able to swim.",
"example_zh": "我會游泳。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "able"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be able to",
"kind": "base"
},
{
"form_key": "am able to",
"kind": "be_present"
},
{
"form_key": "is able to",
"kind": "be_present"
},
{
"form_key": "are able to",
"kind": "be_present"
},
{
"form_key": "was able to",
"kind": "be_past"
},
{
"form_key": "were able to",
"kind": "be_past"
},
{
"form_key": "been able to",
"kind": "be_past"
},
{
"form_key": "being able to",
"kind": "ing"
}
]
},
{
"phrase_key": "be absent from",
"phrase": "be absent from",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_absent_from_1",
"meaning_zh": "缺席",
"example_en": "He was absent from class today.",
"example_zh": "他今天沒來上課。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "absent"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "be absent from",
"kind": "base"
},
{
"form_key": "am absent from",
"kind": "be_present"
},
{
"form_key": "is absent from",
"kind": "be_present"
},
{
"form_key": "are absent from",
"kind": "be_present"
},
{
"form_key": "was absent from",
"kind": "be_past"
},
{
"form_key": "were absent from",
"kind": "be_past"
},
{
"form_key": "been absent from",
"kind": "be_past"
},
{
"form_key": "being absent from",
"kind": "ing"
}
]
},
{
"phrase_key": "be accustomed to",
"phrase": "be accustomed to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_accustomed_to_1",
"meaning_zh": "習慣於",
"example_en": "She is accustomed to cold winters.",
"example_zh": "她習慣寒冷的冬天。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "accustomed"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be accustomed to",
"kind": "base"
},
{
"form_key": "am accustomed to",
"kind": "be_present"
},
{
"form_key": "is accustomed to",
"kind": "be_present"
},
{
"form_key": "are accustomed to",
"kind": "be_present"
},
{
"form_key": "was accustomed to",
"kind": "be_past"
},
{
"form_key": "were accustomed to",
"kind": "be_past"
},
{
"form_key": "been accustomed to",
"kind": "be_past"
},
{
"form_key": "being accustomed to",
"kind": "ing"
}
]
},
{
"phrase_key": "be addicted to",
"phrase": "be addicted to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_addicted_to_1",
"meaning_zh": "沉迷於",
"example_en": "He is addicted to coffee.",
"example_zh": "他對咖啡上癮。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "addicted"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be addicted to",
"kind": "base"
},
{
"form_key": "am addicted to",
"kind": "be_present"
},
{
"form_key": "is addicted to",
"kind": "be_present"
},
{
"form_key": "are addicted to",
"kind": "be_present"
},
{
"form_key": "was addicted to",
"kind": "be_past"
},
{
"form_key": "were addicted to",
"kind": "be_past"
},
{
"form_key": "been addicted to",
"kind": "be_past"
},
{
"form_key": "being addicted to",
"kind": "ing"
}
]
},
{
"phrase_key": "be allergic to",
"phrase": "be allergic to",
"type": "adjective_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "be_allergic_to_1",
"meaning_zh": "對…過敏",
"example_en": "I am allergic to peanuts.",
"example_zh": "我對花生過敏。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "allergic"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be allergic to",
"kind": "base"
},
{
"form_key": "am allergic to",
"kind": "be_present"
},
{
"form_key": "is allergic to",
"kind": "be_present"
},
{
"form_key": "are allergic to",
"kind": "be_present"
},
{
"form_key": "was allergic to",
"kind": "be_past"
},
{
"form_key": "were allergic to",
"kind": "be_past"
},
{
"form_key": "been allergic to",
"kind": "be_past"
},
{
"form_key": "being allergic to",
"kind": "ing"
}
]
},
{
"phrase_key": "be angry with",
"phrase": "be angry with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_angry_with_1",
"meaning_zh": "生…的氣",
"example_en": "Mom is angry with me.",
"example_zh": "媽媽在生我的氣。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "angry"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be angry with",
"kind": "base"
},
{
"form_key": "am angry with",
"kind": "be_present"
},
{
"form_key": "is angry with",
"kind": "be_present"
},
{
"form_key": "are angry with",
"kind": "be_present"
},
{
"form_key": "was angry with",
"kind": "be_past"
},
{
"form_key": "were angry with",
"kind": "be_past"
},
{
"form_key": "been angry with",
"kind": "be_past"
},
{
"form_key": "being angry with",
"kind": "ing"
}
]
},
{
"phrase_key": "be anxious about",
"phrase": "be anxious about",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_anxious_about_1",
"meaning_zh": "對…焦慮",
"example_en": "She is anxious about the results.",
"example_zh": "她對結果感到焦慮。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "anxious"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "be anxious about",
"kind": "base"
},
{
"form_key": "am anxious about",
"kind": "be_present"
},
{
"form_key": "is anxious about",
"kind": "be_present"
},
{
"form_key": "are anxious about",
"kind": "be_present"
},
{
"form_key": "was anxious about",
"kind": "be_past"
},
{
"form_key": "were anxious about",
"kind": "be_past"
},
{
"form_key": "been anxious about",
"kind": "be_past"
},
{
"form_key": "being anxious about",
"kind": "ing"
}
]
},
{
"phrase_key": "be ashamed of",
"phrase": "be ashamed of",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_ashamed_of_1",
"meaning_zh": "以…為恥",
"example_en": "He is ashamed of his mistake.",
"example_zh": "他為自己的錯誤感到羞愧。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "ashamed"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be ashamed of",
"kind": "base"
},
{
"form_key": "am ashamed of",
"kind": "be_present"
},
{
"form_key": "is ashamed of",
"kind": "be_present"
},
{
"form_key": "are ashamed of",
"kind": "be_present"
},
{
"form_key": "was ashamed of",
"kind": "be_past"
},
{
"form_key": "were ashamed of",
"kind": "be_past"
},
{
"form_key": "been ashamed of",
"kind": "be_past"
},
{
"form_key": "being ashamed of",
"kind": "ing"
}
]
},
{
"phrase_key": "be associated with",
"phrase": "be associated with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_associated_with_1",
"meaning_zh": "與…有關聯",
"example_en": "Red is associated with luck.",
"example_zh": "紅色和好運聯想在一起。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "associated"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be associated with",
"kind": "base"
},
{
"form_key": "am associated with",
"kind": "be_present"
},
{
"form_key": "is associated with",
"kind": "be_present"
},
{
"form_key": "are associated with",
"kind": "be_present"
},
{
"form_key": "was associated with",
"kind": "be_past"
},
{
"form_key": "were associated with",
"kind": "be_past"
},
{
"form_key": "been associated with",
"kind": "be_past"
},
{
"form_key": "being associated with",
"kind": "ing"
}
]
},
{
"phrase_key": "be aware of",
"phrase": "be aware of",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_aware_of_1",
"meaning_zh": "意識到",
"example_en": "You should be aware of the risks.",
"example_zh": "你應該意識到這些風險。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "aware"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be aware of",
"kind": "base"
},
{
"form_key": "am aware of",
"kind": "be_present"
},
{
"form_key": "is aware of",
"kind": "be_present"
},
{
"form_key": "are aware of",
"kind": "be_present"
},
{
"form_key": "was aware of",
"kind": "be_past"
},
{
"form_key": "were aware of",
"kind": "be_past"
},
{
"form_key": "been aware of",
"kind": "be_past"
},
{
"form_key": "being aware of",
"kind": "ing"
}
]
},
{
"phrase_key": "be bad at",
"phrase": "be bad at",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_bad_at_1",
"meaning_zh": "不擅長",
"example_en": "I am bad at drawing.",
"example_zh": "我不擅長畫畫。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "bad"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "be bad at",
"kind": "base"
},
{
"form_key": "am bad at",
"kind": "be_present"
},
{
"form_key": "is bad at",
"kind": "be_present"
},
{
"form_key": "are bad at",
"kind": "be_present"
},
{
"form_key": "was bad at",
"kind": "be_past"
},
{
"form_key": "were bad at",
"kind": "be_past"
},
{
"form_key": "been bad at",
"kind": "be_past"
},
{
"form_key": "being bad at",
"kind": "ing"
}
]
},
{
"phrase_key": "be based on",
"phrase": "be based on",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_based_on_1",
"meaning_zh": "以…為基礎",
"example_en": "The movie is based on a true story.",
"example_zh": "這部電影改編自真實故事。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "based"
},
{
"seq": 2,
"role": "preposition",
"text": "on"
}
],
"forms": [
{
"form_key": "be based on",
"kind": "base"
},
{
"form_key": "am based on",
"kind": "be_present"
},
{
"form_key": "is based on",
"kind": "be_present"
},
{
"form_key": "are based on",
"kind": "be_present"
},
{
"form_key": "was based on",
"kind": "be_past"
},
{
"form_key": "were based on",
"kind": "be_past"
},
{
"form_key": "been based on",
"kind": "be_past"
},
{
"form_key": "being based on",
"kind": "ing"
}
]
},
{
"phrase_key": "be bored with",
"phrase": "be bored with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_bored_with_1",
"meaning_zh": "對…厭煩",
"example_en": "I am bored with this game.",
"example_zh": "這個遊戲我玩膩了。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "bored"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be bored with",
"kind": "base"
},
{
"form_key": "am bored with",
"kind": "be_present"
},
{
"form_key": "is bored with",
"kind": "be_present"
},
{
"form_key": "are bored with",
"kind": "be_present"
},
{
"form_key": "was bored with",
"kind": "be_past"
},
{
"form_key": "were bored with",
"kind": "be_past"
},
{
"form_key": "been bored with",
"kind": "be_past"
},
{
"form_key": "being bored with",
"kind": "ing"
}
]
},
{
"phrase_key": "be capable of",
"phrase": "be capable of",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_capable_of_1",
"meaning_zh": "有能力",
"example_en": "She is capable of running a company.",
"example_zh": "她有能力經營一家公司。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "capable"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be capable of",
"kind": "base"
},
{
"form_key": "am capable of",
"kind": "be_present"
},
{
"form_key": "is capable of",
"kind": "be_present"
},
{
"form_key": "are capable of",
"kind": "be_present"
},
{
"form_key": "was capable of",
"kind": "be_past"
},
{
"form_key": "were capable of",
"kind": "be_past"
},
{
"form_key": "been capable of",
"kind": "be_past"
},
{
"form_key": "being capable of",
"kind": "ing"
}
]
},
{
"phrase_key": "be careful with",
"phrase": "be careful with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_careful_with_1",
"meaning_zh": "小心對待",
"example_en": "Be careful with that glass.",
"example_zh": "拿那個杯子要小心。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "careful"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be careful with",
"kind": "base"
},
{
"form_key": "am careful with",
"kind": "be_present"
},
{
"form_key": "is careful with",
"kind": "be_present"
},
{
"form_key": "are careful with",
"kind": "be_present"
},
{
"form_key": "was careful with",
"kind": "be_past"
},
{
"form_key": "were careful with",
"kind": "be_past"
},
{
"form_key": "been careful with",
"kind": "be_past"
},
{
"form_key": "being careful with",
"kind": "ing"
}
]
},
{
"phrase_key": "be certain of",
"phrase": "be certain of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_certain_of_1",
"meaning_zh": "確信",
"example_en": "I am certain of his honesty.",
"example_zh": "我確信他是誠實的。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "certain"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be certain of",
"kind": "base"
},
{
"form_key": "am certain of",
"kind": "be_present"
},
{
"form_key": "is certain of",
"kind": "be_present"
},
{
"form_key": "are certain of",
"kind": "be_present"
},
{
"form_key": "was certain of",
"kind": "be_past"
},
{
"form_key": "were certain of",
"kind": "be_past"
},
{
"form_key": "been certain of",
"kind": "be_past"
},
{
"form_key": "being certain of",
"kind": "ing"
}
]
},
{
"phrase_key": "be committed to",
"phrase": "be committed to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_committed_to_1",
"meaning_zh": "致力於",
"example_en": "We are committed to safety.",
"example_zh": "我們致力於安全。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "committed"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be committed to",
"kind": "base"
},
{
"form_key": "am committed to",
"kind": "be_present"
},
{
"form_key": "is committed to",
"kind": "be_present"
},
{
"form_key": "are committed to",
"kind": "be_present"
},
{
"form_key": "was committed to",
"kind": "be_past"
},
{
"form_key": "were committed to",
"kind": "be_past"
},
{
"form_key": "been committed to",
"kind": "be_past"
},
{
"form_key": "being committed to",
"kind": "ing"
}
]
},
{
"phrase_key": "be concerned about",
"phrase": "be concerned about",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_concerned_about_1",
"meaning_zh": "擔憂",
"example_en": "Doctors are concerned about his health.",
"example_zh": "醫生擔心他的健康。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "concerned"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "be concerned about",
"kind": "base"
},
{
"form_key": "am concerned about",
"kind": "be_present"
},
{
"form_key": "is concerned about",
"kind": "be_present"
},
{
"form_key": "are concerned about",
"kind": "be_present"
},
{
"form_key": "was concerned about",
"kind": "be_past"
},
{
"form_key": "were concerned about",
"kind": "be_past"
},
{
"form_key": "been concerned about",
"kind": "be_past"
},
{
"form_key": "being concerned about",
"kind": "ing"
}
]
},
{
"phrase_key": "be connected to",
"phrase": "be connected to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_connected_to_1",
"meaning_zh": "與…相連",
"example_en": "The printer is connected to my laptop.",
"example_zh": "印表機連著我的筆電。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "connected"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be connected to",
"kind": "base"
},
{
"form_key": "am connected to",
"kind": "be_present"
},
{
"form_key": "is connected to",
"kind": "be_present"
},
{
"form_key": "are connected to",
"kind": "be_present"
},
{
"form_key": "was connected to",
"kind": "be_past"
},
{
"form_key": "were connected to",
"kind": "be_past"
},
{
"form_key": "been connected to",
"kind": "be_past"
},
{
"form_key": "being connected to",
"kind": "ing"
}
]
},
{
"phrase_key": "be content with",
"phrase": "be content with",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_content_with_1",
"meaning_zh": "滿足於",
"example_en": "He is content with a simple life.",
"example_zh": "他滿足於簡單的生活。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "content"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be content with",
"kind": "base"
},
{
"form_key": "am content with",
"kind": "be_present"
},
{
"form_key": "is content with",
"kind": "be_present"
},
{
"form_key": "are content with",
"kind": "be_present"
},
{
"form_key": "was content with",
"kind": "be_past"
},
{
"form_key": "were content with",
"kind": "be_past"
},
{
"form_key": "been content with",
"kind": "be_past"
},
{
"form_key": "being content with",
"kind": "ing"
}
]
},
{
"phrase_key": "be convinced of",
"phrase": "be convinced of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_convinced_of_1",
"meaning_zh": "確信",
"example_en": "I am convinced of her talent.",
"example_zh": "我深信她有才華。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "convinced"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be convinced of",
"kind": "base"
},
{
"form_key": "am convinced of",
"kind": "be_present"
},
{
"form_key": "is convinced of",
"kind": "be_present"
},
{
"form_key": "are convinced of",
"kind": "be_present"
},
{
"form_key": "was convinced of",
"kind": "be_past"
},
{
"form_key": "were convinced of",
"kind": "be_past"
},
{
"form_key": "been convinced of",
"kind": "be_past"
},
{
"form_key": "being convinced of",
"kind": "ing"
}
]
},
{
"phrase_key": "be crowded with",
"phrase": "be crowded with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_crowded_with_1",
"meaning_zh": "擠滿",
"example_en": "The street is crowded with tourists.",
"example_zh": "街上擠滿了觀光客。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "crowded"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be crowded with",
"kind": "base"
},
{
"form_key": "am crowded with",
"kind": "be_present"
},
{
"form_key": "is crowded with",
"kind": "be_present"
},
{
"form_key": "are crowded with",
"kind": "be_present"
},
{
"form_key": "was crowded with",
"kind": "be_past"
},
{
"form_key": "were crowded with",
"kind": "be_past"
},
{
"form_key": "been crowded with",
"kind": "be_past"
},
{
"form_key": "being crowded with",
"kind": "ing"
}
]
},
{
"phrase_key": "be curious about",
"phrase": "be curious about",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_curious_about_1",
"meaning_zh": "對…好奇",
"example_en": "Kids are curious about everything.",
"example_zh": "小孩對什麼都好奇。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "curious"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "be curious about",
"kind": "base"
},
{
"form_key": "am curious about",
"kind": "be_present"
},
{
"form_key": "is curious about",
"kind": "be_present"
},
{
"form_key": "are curious about",
"kind": "be_present"
},
{
"form_key": "was curious about",
"kind": "be_past"
},
{
"form_key": "were curious about",
"kind": "be_past"
},
{
"form_key": "been curious about",
"kind": "be_past"
},
{
"form_key": "being curious about",
"kind": "ing"
}
]
},
{
"phrase_key": "be dedicated to",
"phrase": "be dedicated to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_dedicated_to_1",
"meaning_zh": "奉獻於",
"example_en": "This book is dedicated to my father.",
"example_zh": "這本書獻給我父親。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "dedicated"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be dedicated to",
"kind": "base"
},
{
"form_key": "am dedicated to",
"kind": "be_present"
},
{
"form_key": "is dedicated to",
"kind": "be_present"
},
{
"form_key": "are dedicated to",
"kind": "be_present"
},
{
"form_key": "was dedicated to",
"kind": "be_past"
},
{
"form_key": "were dedicated to",
"kind": "be_past"
},
{
"form_key": "been dedicated to",
"kind": "be_past"
},
{
"form_key": "being dedicated to",
"kind": "ing"
}
]
},
{
"phrase_key": "be disappointed with",
"phrase": "be disappointed with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_disappointed_with_1",
"meaning_zh": "對…失望",
"example_en": "She was disappointed with her score.",
"example_zh": "她對自己的分數很失望。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "disappointed"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be disappointed with",
"kind": "base"
},
{
"form_key": "am disappointed with",
"kind": "be_present"
},
{
"form_key": "is disappointed with",
"kind": "be_present"
},
{
"form_key": "are disappointed with",
"kind": "be_present"
},
{
"form_key": "was disappointed with",
"kind": "be_past"
},
{
"form_key": "were disappointed with",
"kind": "be_past"
},
{
"form_key": "been disappointed with",
"kind": "be_past"
},
{
"form_key": "being disappointed with",
"kind": "ing"
}
]
},
{
"phrase_key": "be eager for",
"phrase": "be eager for",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_eager_for_1",
"meaning_zh": "渴望",
"example_en": "The fans are eager for news.",
"example_zh": "粉絲渴望得到消息。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "eager"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be eager for",
"kind": "base"
},
{
"form_key": "am eager for",
"kind": "be_present"
},
{
"form_key": "is eager for",
"kind": "be_present"
},
{
"form_key": "are eager for",
"kind": "be_present"
},
{
"form_key": "was eager for",
"kind": "be_past"
},
{
"form_key": "were eager for",
"kind": "be_past"
},
{
"form_key": "been eager for",
"kind": "be_past"
},
{
"form_key": "being eager for",
"kind": "ing"
}
]
},
{
"phrase_key": "be eligible for",
"phrase": "be eligible for",
"type": "adjective_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "be_eligible_for_1",
"meaning_zh": "有資格",
"example_en": "You are eligible for a discount.",
"example_zh": "你符合折扣資格。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "eligible"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be eligible for",
"kind": "base"
},
{
"form_key": "am eligible for",
"kind": "be_present"
},
{
"form_key": "is eligible for",
"kind": "be_present"
},
{
"form_key": "are eligible for",
"kind": "be_present"
},
{
"form_key": "was eligible for",
"kind": "be_past"
},
{
"form_key": "were eligible for",
"kind": "be_past"
},
{
"form_key": "been eligible for",
"kind": "be_past"
},
{
"form_key": "being eligible for",
"kind": "ing"
}
]
},
{
"phrase_key": "be engaged in",
"phrase": "be engaged in",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_engaged_in_1",
"meaning_zh": "從事",
"example_en": "They are engaged in research.",
"example_zh": "他們正從事研究。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "engaged"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "be engaged in",
"kind": "base"
},
{
"form_key": "am engaged in",
"kind": "be_present"
},
{
"form_key": "is engaged in",
"kind": "be_present"
},
{
"form_key": "are engaged in",
"kind": "be_present"
},
{
"form_key": "was engaged in",
"kind": "be_past"
},
{
"form_key": "were engaged in",
"kind": "be_past"
},
{
"form_key": "been engaged in",
"kind": "be_past"
},
{
"form_key": "being engaged in",
"kind": "ing"
}
]
},
{
"phrase_key": "be equal to",
"phrase": "be equal to",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_equal_to_1",
"meaning_zh": "等於",
"example_en": "One foot is equal to twelve inches.",
"example_zh": "一英尺等於十二英寸。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "equal"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be equal to",
"kind": "base"
},
{
"form_key": "am equal to",
"kind": "be_present"
},
{
"form_key": "is equal to",
"kind": "be_present"
},
{
"form_key": "are equal to",
"kind": "be_present"
},
{
"form_key": "was equal to",
"kind": "be_past"
},
{
"form_key": "were equal to",
"kind": "be_past"
},
{
"form_key": "been equal to",
"kind": "be_past"
},
{
"form_key": "being equal to",
"kind": "ing"
}
]
},
{
"phrase_key": "be equipped with",
"phrase": "be equipped with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_equipped_with_1",
"meaning_zh": "配備",
"example_en": "The room is equipped with a projector.",
"example_zh": "這間教室配有投影機。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "equipped"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be equipped with",
"kind": "base"
},
{
"form_key": "am equipped with",
"kind": "be_present"
},
{
"form_key": "is equipped with",
"kind": "be_present"
},
{
"form_key": "are equipped with",
"kind": "be_present"
},
{
"form_key": "was equipped with",
"kind": "be_past"
},
{
"form_key": "were equipped with",
"kind": "be_past"
},
{
"form_key": "been equipped with",
"kind": "be_past"
},
{
"form_key": "being equipped with",
"kind": "ing"
}
]
},
{
"phrase_key": "be excited about",
"phrase": "be excited about",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_excited_about_1",
"meaning_zh": "對…興奮",
"example_en": "I am excited about the trip.",
"example_zh": "我對這趟旅行很興奮。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "excited"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "be excited about",
"kind": "base"
},
{
"form_key": "am excited about",
"kind": "be_present"
},
{
"form_key": "is excited about",
"kind": "be_present"
},
{
"form_key": "are excited about",
"kind": "be_present"
},
{
"form_key": "was excited about",
"kind": "be_past"
},
{
"form_key": "were excited about",
"kind": "be_past"
},
{
"form_key": "been excited about",
"kind": "be_past"
},
{
"form_key": "being excited about",
"kind": "ing"
}
]
},
{
"phrase_key": "be exposed to",
"phrase": "be exposed to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_exposed_to_1",
"meaning_zh": "暴露於",
"example_en": "Workers were exposed to dust.",
"example_zh": "工人暴露在粉塵中。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "exposed"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be exposed to",
"kind": "base"
},
{
"form_key": "am exposed to",
"kind": "be_present"
},
{
"form_key": "is exposed to",
"kind": "be_present"
},
{
"form_key": "are exposed to",
"kind": "be_present"
},
{
"form_key": "was exposed to",
"kind": "be_past"
},
{
"form_key": "were exposed to",
"kind": "be_past"
},
{
"form_key": "been exposed to",
"kind": "be_past"
},
{
"form_key": "being exposed to",
"kind": "ing"
}
]
},
{
"phrase_key": "be faithful to",
"phrase": "be faithful to",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_faithful_to_1",
"meaning_zh": "忠於",
"example_en": "The film is faithful to the book.",
"example_zh": "這部電影忠於原著。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "faithful"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be faithful to",
"kind": "base"
},
{
"form_key": "am faithful to",
"kind": "be_present"
},
{
"form_key": "is faithful to",
"kind": "be_present"
},
{
"form_key": "are faithful to",
"kind": "be_present"
},
{
"form_key": "was faithful to",
"kind": "be_past"
},
{
"form_key": "were faithful to",
"kind": "be_past"
},
{
"form_key": "been faithful to",
"kind": "be_past"
},
{
"form_key": "being faithful to",
"kind": "ing"
}
]
},
{
"phrase_key": "be familiar with",
"phrase": "be familiar with",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_familiar_with_1",
"meaning_zh": "熟悉",
"example_en": "I am familiar with this app.",
"example_zh": "我很熟這個 App。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "familiar"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be familiar with",
"kind": "base"
},
{
"form_key": "am familiar with",
"kind": "be_present"
},
{
"form_key": "is familiar with",
"kind": "be_present"
},
{
"form_key": "are familiar with",
"kind": "be_present"
},
{
"form_key": "was familiar with",
"kind": "be_past"
},
{
"form_key": "were familiar with",
"kind": "be_past"
},
{
"form_key": "been familiar with",
"kind": "be_past"
},
{
"form_key": "being familiar with",
"kind": "ing"
}
]
},
{
"phrase_key": "be fed up with",
"phrase": "be fed up with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_fed_up_with_1",
"meaning_zh": "受夠了",
"example_en": "I am fed up with the noise.",
"example_zh": "我受夠這個噪音了。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "fed up"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be fed up with",
"kind": "base"
},
{
"form_key": "am fed up with",
"kind": "be_present"
},
{
"form_key": "is fed up with",
"kind": "be_present"
},
{
"form_key": "are fed up with",
"kind": "be_present"
},
{
"form_key": "was fed up with",
"kind": "be_past"
},
{
"form_key": "were fed up with",
"kind": "be_past"
},
{
"form_key": "been fed up with",
"kind": "be_past"
},
{
"form_key": "being fed up with",
"kind": "ing"
}
]
},
{
"phrase_key": "be fond of",
"phrase": "be fond of",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_fond_of_1",
"meaning_zh": "喜愛",
"example_en": "She is fond of cats.",
"example_zh": "她很喜歡貓。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "fond"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be fond of",
"kind": "base"
},
{
"form_key": "am fond of",
"kind": "be_present"
},
{
"form_key": "is fond of",
"kind": "be_present"
},
{
"form_key": "are fond of",
"kind": "be_present"
},
{
"form_key": "was fond of",
"kind": "be_past"
},
{
"form_key": "were fond of",
"kind": "be_past"
},
{
"form_key": "been fond of",
"kind": "be_past"
},
{
"form_key": "being fond of",
"kind": "ing"
}
]
},
{
"phrase_key": "be free from",
"phrase": "be free from",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_free_from_1",
"meaning_zh": "不受…",
"example_en": "This juice is free from sugar.",
"example_zh": "這果汁不含糖。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "free"
},
{
"seq": 2,
"role": "preposition",
"text": "from"
}
],
"forms": [
{
"form_key": "be free from",
"kind": "base"
},
{
"form_key": "am free from",
"kind": "be_present"
},
{
"form_key": "is free from",
"kind": "be_present"
},
{
"form_key": "are free from",
"kind": "be_present"
},
{
"form_key": "was free from",
"kind": "be_past"
},
{
"form_key": "were free from",
"kind": "be_past"
},
{
"form_key": "been free from",
"kind": "be_past"
},
{
"form_key": "being free from",
"kind": "ing"
}
]
},
{
"phrase_key": "be friendly to",
"phrase": "be friendly to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_friendly_to_1",
"meaning_zh": "對…友善",
"example_en": "The locals are friendly to visitors.",
"example_zh": "當地人對遊客很友善。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "friendly"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be friendly to",
"kind": "base"
},
{
"form_key": "am friendly to",
"kind": "be_present"
},
{
"form_key": "is friendly to",
"kind": "be_present"
},
{
"form_key": "are friendly to",
"kind": "be_present"
},
{
"form_key": "was friendly to",
"kind": "be_past"
},
{
"form_key": "were friendly to",
"kind": "be_past"
},
{
"form_key": "been friendly to",
"kind": "be_past"
},
{
"form_key": "being friendly to",
"kind": "ing"
}
]
},
{
"phrase_key": "be grateful for",
"phrase": "be grateful for",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_grateful_for_1",
"meaning_zh": "感激",
"example_en": "I am grateful for your help.",
"example_zh": "我很感謝你的幫忙。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "grateful"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be grateful for",
"kind": "base"
},
{
"form_key": "am grateful for",
"kind": "be_present"
},
{
"form_key": "is grateful for",
"kind": "be_present"
},
{
"form_key": "are grateful for",
"kind": "be_present"
},
{
"form_key": "was grateful for",
"kind": "be_past"
},
{
"form_key": "were grateful for",
"kind": "be_past"
},
{
"form_key": "been grateful for",
"kind": "be_past"
},
{
"form_key": "being grateful for",
"kind": "ing"
}
]
},
{
"phrase_key": "be guilty of",
"phrase": "be guilty of",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_guilty_of_1",
"meaning_zh": "犯有",
"example_en": "He was guilty of theft.",
"example_zh": "他犯了竊盜罪。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "guilty"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be guilty of",
"kind": "base"
},
{
"form_key": "am guilty of",
"kind": "be_present"
},
{
"form_key": "is guilty of",
"kind": "be_present"
},
{
"form_key": "are guilty of",
"kind": "be_present"
},
{
"form_key": "was guilty of",
"kind": "be_past"
},
{
"form_key": "were guilty of",
"kind": "be_past"
},
{
"form_key": "been guilty of",
"kind": "be_past"
},
{
"form_key": "being guilty of",
"kind": "ing"
}
]
},
{
"phrase_key": "be happy with",
"phrase": "be happy with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_happy_with_1",
"meaning_zh": "對…滿意",
"example_en": "I am happy with the result.",
"example_zh": "我對結果很滿意。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "happy"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be happy with",
"kind": "base"
},
{
"form_key": "am happy with",
"kind": "be_present"
},
{
"form_key": "is happy with",
"kind": "be_present"
},
{
"form_key": "are happy with",
"kind": "be_present"
},
{
"form_key": "was happy with",
"kind": "be_past"
},
{
"form_key": "were happy with",
"kind": "be_past"
},
{
"form_key": "been happy with",
"kind": "be_past"
},
{
"form_key": "being happy with",
"kind": "ing"
}
]
},
{
"phrase_key": "be harmful to",
"phrase": "be harmful to",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_harmful_to_1",
"meaning_zh": "對…有害",
"example_en": "Smoke is harmful to children.",
"example_zh": "菸對小孩有害。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "harmful"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be harmful to",
"kind": "base"
},
{
"form_key": "am harmful to",
"kind": "be_present"
},
{
"form_key": "is harmful to",
"kind": "be_present"
},
{
"form_key": "are harmful to",
"kind": "be_present"
},
{
"form_key": "was harmful to",
"kind": "be_past"
},
{
"form_key": "were harmful to",
"kind": "be_past"
},
{
"form_key": "been harmful to",
"kind": "be_past"
},
{
"form_key": "being harmful to",
"kind": "ing"
}
]
},
{
"phrase_key": "be honest with",
"phrase": "be honest with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_honest_with_1",
"meaning_zh": "對…誠實",
"example_en": "Be honest with me.",
"example_zh": "跟我說實話。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "honest"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be honest with",
"kind": "base"
},
{
"form_key": "am honest with",
"kind": "be_present"
},
{
"form_key": "is honest with",
"kind": "be_present"
},
{
"form_key": "are honest with",
"kind": "be_present"
},
{
"form_key": "was honest with",
"kind": "be_past"
},
{
"form_key": "were honest with",
"kind": "be_past"
},
{
"form_key": "been honest with",
"kind": "be_past"
},
{
"form_key": "being honest with",
"kind": "ing"
}
]
},
{
"phrase_key": "be important to",
"phrase": "be important to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_important_to_1",
"meaning_zh": "對…重要",
"example_en": "Family is important to me.",
"example_zh": "家人對我很重要。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "important"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be important to",
"kind": "base"
},
{
"form_key": "am important to",
"kind": "be_present"
},
{
"form_key": "is important to",
"kind": "be_present"
},
{
"form_key": "are important to",
"kind": "be_present"
},
{
"form_key": "was important to",
"kind": "be_past"
},
{
"form_key": "were important to",
"kind": "be_past"
},
{
"form_key": "been important to",
"kind": "be_past"
},
{
"form_key": "being important to",
"kind": "ing"
}
]
},
{
"phrase_key": "be independent of",
"phrase": "be independent of",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_independent_of_1",
"meaning_zh": "不依賴",
"example_en": "The court is independent of the government.",
"example_zh": "法院獨立於政府之外。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "independent"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be independent of",
"kind": "base"
},
{
"form_key": "am independent of",
"kind": "be_present"
},
{
"form_key": "is independent of",
"kind": "be_present"
},
{
"form_key": "are independent of",
"kind": "be_present"
},
{
"form_key": "was independent of",
"kind": "be_past"
},
{
"form_key": "were independent of",
"kind": "be_past"
},
{
"form_key": "been independent of",
"kind": "be_past"
},
{
"form_key": "being independent of",
"kind": "ing"
}
]
},
{
"phrase_key": "be involved in",
"phrase": "be involved in",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_involved_in_1",
"meaning_zh": "參與",
"example_en": "She is involved in the school play.",
"example_zh": "她有參與學校的話劇。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "involved"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "be involved in",
"kind": "base"
},
{
"form_key": "am involved in",
"kind": "be_present"
},
{
"form_key": "is involved in",
"kind": "be_present"
},
{
"form_key": "are involved in",
"kind": "be_present"
},
{
"form_key": "was involved in",
"kind": "be_past"
},
{
"form_key": "were involved in",
"kind": "be_past"
},
{
"form_key": "been involved in",
"kind": "be_past"
},
{
"form_key": "being involved in",
"kind": "ing"
}
]
},
{
"phrase_key": "be jealous of",
"phrase": "be jealous of",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_jealous_of_1",
"meaning_zh": "嫉妒",
"example_en": "He is jealous of his brother.",
"example_zh": "他嫉妒他哥哥。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "jealous"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be jealous of",
"kind": "base"
},
{
"form_key": "am jealous of",
"kind": "be_present"
},
{
"form_key": "is jealous of",
"kind": "be_present"
},
{
"form_key": "are jealous of",
"kind": "be_present"
},
{
"form_key": "was jealous of",
"kind": "be_past"
},
{
"form_key": "were jealous of",
"kind": "be_past"
},
{
"form_key": "been jealous of",
"kind": "be_past"
},
{
"form_key": "being jealous of",
"kind": "ing"
}
]
},
{
"phrase_key": "be known as",
"phrase": "be known as",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_known_as_1",
"meaning_zh": "被稱為",
"example_en": "He is known as the father of jazz.",
"example_zh": "他被稱為爵士樂之父。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "known"
},
{
"seq": 2,
"role": "preposition",
"text": "as"
}
],
"forms": [
{
"form_key": "be known as",
"kind": "base"
},
{
"form_key": "am known as",
"kind": "be_present"
},
{
"form_key": "is known as",
"kind": "be_present"
},
{
"form_key": "are known as",
"kind": "be_present"
},
{
"form_key": "was known as",
"kind": "be_past"
},
{
"form_key": "were known as",
"kind": "be_past"
},
{
"form_key": "been known as",
"kind": "be_past"
},
{
"form_key": "being known as",
"kind": "ing"
}
]
},
{
"phrase_key": "be late for",
"phrase": "be late for",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_late_for_1",
"meaning_zh": "遲到",
"example_en": "Don't be late for school.",
"example_zh": "上學不要遲到。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "late"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be late for",
"kind": "base"
},
{
"form_key": "am late for",
"kind": "be_present"
},
{
"form_key": "is late for",
"kind": "be_present"
},
{
"form_key": "are late for",
"kind": "be_present"
},
{
"form_key": "was late for",
"kind": "be_past"
},
{
"form_key": "were late for",
"kind": "be_past"
},
{
"form_key": "been late for",
"kind": "be_past"
},
{
"form_key": "being late for",
"kind": "ing"
}
]
},
{
"phrase_key": "be limited to",
"phrase": "be limited to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_limited_to_1",
"meaning_zh": "限於",
"example_en": "The offer is limited to members.",
"example_zh": "這個優惠僅限會員。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "limited"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be limited to",
"kind": "base"
},
{
"form_key": "am limited to",
"kind": "be_present"
},
{
"form_key": "is limited to",
"kind": "be_present"
},
{
"form_key": "are limited to",
"kind": "be_present"
},
{
"form_key": "was limited to",
"kind": "be_past"
},
{
"form_key": "were limited to",
"kind": "be_past"
},
{
"form_key": "been limited to",
"kind": "be_past"
},
{
"form_key": "being limited to",
"kind": "ing"
}
]
},
{
"phrase_key": "be located in",
"phrase": "be located in",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_located_in_1",
"meaning_zh": "位於",
"example_en": "The museum is located in the old town.",
"example_zh": "博物館位於舊城區。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "located"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "be located in",
"kind": "base"
},
{
"form_key": "am located in",
"kind": "be_present"
},
{
"form_key": "is located in",
"kind": "be_present"
},
{
"form_key": "are located in",
"kind": "be_present"
},
{
"form_key": "was located in",
"kind": "be_past"
},
{
"form_key": "were located in",
"kind": "be_past"
},
{
"form_key": "been located in",
"kind": "be_past"
},
{
"form_key": "being located in",
"kind": "ing"
}
]
},
{
"phrase_key": "be made of",
"phrase": "be made of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_made_of_1",
"meaning_zh": "由…製成",
"example_en": "This table is made of wood.",
"example_zh": "這張桌子是木頭做的。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "made"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be made of",
"kind": "base"
},
{
"form_key": "am made of",
"kind": "be_present"
},
{
"form_key": "is made of",
"kind": "be_present"
},
{
"form_key": "are made of",
"kind": "be_present"
},
{
"form_key": "was made of",
"kind": "be_past"
},
{
"form_key": "were made of",
"kind": "be_past"
},
{
"form_key": "been made of",
"kind": "be_past"
},
{
"form_key": "being made of",
"kind": "ing"
}
]
},
{
"phrase_key": "be married to",
"phrase": "be married to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_married_to_1",
"meaning_zh": "嫁娶",
"example_en": "She is married to a doctor.",
"example_zh": "她嫁給一位醫生。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "married"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be married to",
"kind": "base"
},
{
"form_key": "am married to",
"kind": "be_present"
},
{
"form_key": "is married to",
"kind": "be_present"
},
{
"form_key": "are married to",
"kind": "be_present"
},
{
"form_key": "was married to",
"kind": "be_past"
},
{
"form_key": "were married to",
"kind": "be_past"
},
{
"form_key": "been married to",
"kind": "be_past"
},
{
"form_key": "being married to",
"kind": "ing"
}
]
},
{
"phrase_key": "be nervous about",
"phrase": "be nervous about",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_nervous_about_1",
"meaning_zh": "對…緊張",
"example_en": "I am nervous about the interview.",
"example_zh": "我對面試很緊張。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "nervous"
},
{
"seq": 2,
"role": "preposition",
"text": "about"
}
],
"forms": [
{
"form_key": "be nervous about",
"kind": "base"
},
{
"form_key": "am nervous about",
"kind": "be_present"
},
{
"form_key": "is nervous about",
"kind": "be_present"
},
{
"form_key": "are nervous about",
"kind": "be_present"
},
{
"form_key": "was nervous about",
"kind": "be_past"
},
{
"form_key": "were nervous about",
"kind": "be_past"
},
{
"form_key": "been nervous about",
"kind": "be_past"
},
{
"form_key": "being nervous about",
"kind": "ing"
}
]
},
{
"phrase_key": "be opposed to",
"phrase": "be opposed to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_opposed_to_1",
"meaning_zh": "反對",
"example_en": "They are opposed to the new tax.",
"example_zh": "他們反對新稅制。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "opposed"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be opposed to",
"kind": "base"
},
{
"form_key": "am opposed to",
"kind": "be_present"
},
{
"form_key": "is opposed to",
"kind": "be_present"
},
{
"form_key": "are opposed to",
"kind": "be_present"
},
{
"form_key": "was opposed to",
"kind": "be_past"
},
{
"form_key": "were opposed to",
"kind": "be_past"
},
{
"form_key": "been opposed to",
"kind": "be_past"
},
{
"form_key": "being opposed to",
"kind": "ing"
}
]
},
{
"phrase_key": "be patient with",
"phrase": "be patient with",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_patient_with_1",
"meaning_zh": "對…有耐心",
"example_en": "Be patient with beginners.",
"example_zh": "對初學者要有耐心。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "patient"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be patient with",
"kind": "base"
},
{
"form_key": "am patient with",
"kind": "be_present"
},
{
"form_key": "is patient with",
"kind": "be_present"
},
{
"form_key": "are patient with",
"kind": "be_present"
},
{
"form_key": "was patient with",
"kind": "be_past"
},
{
"form_key": "were patient with",
"kind": "be_past"
},
{
"form_key": "been patient with",
"kind": "be_past"
},
{
"form_key": "being patient with",
"kind": "ing"
}
]
},
{
"phrase_key": "be pleased with",
"phrase": "be pleased with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_pleased_with_1",
"meaning_zh": "對…滿意",
"example_en": "The coach is pleased with the team.",
"example_zh": "教練對這支隊伍很滿意。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "pleased"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be pleased with",
"kind": "base"
},
{
"form_key": "am pleased with",
"kind": "be_present"
},
{
"form_key": "is pleased with",
"kind": "be_present"
},
{
"form_key": "are pleased with",
"kind": "be_present"
},
{
"form_key": "was pleased with",
"kind": "be_past"
},
{
"form_key": "were pleased with",
"kind": "be_past"
},
{
"form_key": "been pleased with",
"kind": "be_past"
},
{
"form_key": "being pleased with",
"kind": "ing"
}
]
},
{
"phrase_key": "be popular with",
"phrase": "be popular with",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_popular_with_1",
"meaning_zh": "受…歡迎",
"example_en": "This game is popular with teenagers.",
"example_zh": "這款遊戲很受青少年歡迎。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "popular"
},
{
"seq": 2,
"role": "preposition",
"text": "with"
}
],
"forms": [
{
"form_key": "be popular with",
"kind": "base"
},
{
"form_key": "am popular with",
"kind": "be_present"
},
{
"form_key": "is popular with",
"kind": "be_present"
},
{
"form_key": "are popular with",
"kind": "be_present"
},
{
"form_key": "was popular with",
"kind": "be_past"
},
{
"form_key": "were popular with",
"kind": "be_past"
},
{
"form_key": "been popular with",
"kind": "be_past"
},
{
"form_key": "being popular with",
"kind": "ing"
}
]
},
{
"phrase_key": "be related to",
"phrase": "be related to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_related_to_1",
"meaning_zh": "與…有關",
"example_en": "His job is related to music.",
"example_zh": "他的工作跟音樂有關。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "related"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be related to",
"kind": "base"
},
{
"form_key": "am related to",
"kind": "be_present"
},
{
"form_key": "is related to",
"kind": "be_present"
},
{
"form_key": "are related to",
"kind": "be_present"
},
{
"form_key": "was related to",
"kind": "be_past"
},
{
"form_key": "were related to",
"kind": "be_past"
},
{
"form_key": "been related to",
"kind": "be_past"
},
{
"form_key": "being related to",
"kind": "ing"
}
]
},
{
"phrase_key": "be responsible for",
"phrase": "be responsible for",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_responsible_for_1",
"meaning_zh": "負責",
"example_en": "She is responsible for sales.",
"example_zh": "她負責業務銷售。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "responsible"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be responsible for",
"kind": "base"
},
{
"form_key": "am responsible for",
"kind": "be_present"
},
{
"form_key": "is responsible for",
"kind": "be_present"
},
{
"form_key": "are responsible for",
"kind": "be_present"
},
{
"form_key": "was responsible for",
"kind": "be_past"
},
{
"form_key": "were responsible for",
"kind": "be_past"
},
{
"form_key": "been responsible for",
"kind": "be_past"
},
{
"form_key": "being responsible for",
"kind": "ing"
}
]
},
{
"phrase_key": "be rich in",
"phrase": "be rich in",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_rich_in_1",
"meaning_zh": "富含",
"example_en": "Oranges are rich in vitamin C.",
"example_zh": "柳丁富含維生素 C。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "rich"
},
{
"seq": 2,
"role": "preposition",
"text": "in"
}
],
"forms": [
{
"form_key": "be rich in",
"kind": "base"
},
{
"form_key": "am rich in",
"kind": "be_present"
},
{
"form_key": "is rich in",
"kind": "be_present"
},
{
"form_key": "are rich in",
"kind": "be_present"
},
{
"form_key": "was rich in",
"kind": "be_past"
},
{
"form_key": "were rich in",
"kind": "be_past"
},
{
"form_key": "been rich in",
"kind": "be_past"
},
{
"form_key": "being rich in",
"kind": "ing"
}
]
},
{
"phrase_key": "be scared of",
"phrase": "be scared of",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_scared_of_1",
"meaning_zh": "害怕",
"example_en": "He is scared of dogs.",
"example_zh": "他怕狗。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "scared"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be scared of",
"kind": "base"
},
{
"form_key": "am scared of",
"kind": "be_present"
},
{
"form_key": "is scared of",
"kind": "be_present"
},
{
"form_key": "are scared of",
"kind": "be_present"
},
{
"form_key": "was scared of",
"kind": "be_past"
},
{
"form_key": "were scared of",
"kind": "be_past"
},
{
"form_key": "been scared of",
"kind": "be_past"
},
{
"form_key": "being scared of",
"kind": "ing"
}
]
},
{
"phrase_key": "be short of",
"phrase": "be short of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_short_of_1",
"meaning_zh": "缺少",
"example_en": "We are short of time.",
"example_zh": "我們時間不夠。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "short"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be short of",
"kind": "base"
},
{
"form_key": "am short of",
"kind": "be_present"
},
{
"form_key": "is short of",
"kind": "be_present"
},
{
"form_key": "are short of",
"kind": "be_present"
},
{
"form_key": "was short of",
"kind": "be_past"
},
{
"form_key": "were short of",
"kind": "be_past"
},
{
"form_key": "been short of",
"kind": "be_past"
},
{
"form_key": "being short of",
"kind": "ing"
}
]
},
{
"phrase_key": "be sick of",
"phrase": "be sick of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_sick_of_1",
"meaning_zh": "厭倦",
"example_en": "I am sick of rain.",
"example_zh": "我受夠下雨了。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "sick"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be sick of",
"kind": "base"
},
{
"form_key": "am sick of",
"kind": "be_present"
},
{
"form_key": "is sick of",
"kind": "be_present"
},
{
"form_key": "are sick of",
"kind": "be_present"
},
{
"form_key": "was sick of",
"kind": "be_past"
},
{
"form_key": "were sick of",
"kind": "be_past"
},
{
"form_key": "been sick of",
"kind": "be_past"
},
{
"form_key": "being sick of",
"kind": "ing"
}
]
},
{
"phrase_key": "be sorry for",
"phrase": "be sorry for",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_sorry_for_1",
"meaning_zh": "為…抱歉",
"example_en": "I am sorry for the delay.",
"example_zh": "抱歉耽擱了。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "sorry"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be sorry for",
"kind": "base"
},
{
"form_key": "am sorry for",
"kind": "be_present"
},
{
"form_key": "is sorry for",
"kind": "be_present"
},
{
"form_key": "are sorry for",
"kind": "be_present"
},
{
"form_key": "was sorry for",
"kind": "be_past"
},
{
"form_key": "were sorry for",
"kind": "be_past"
},
{
"form_key": "been sorry for",
"kind": "be_past"
},
{
"form_key": "being sorry for",
"kind": "ing"
}
]
},
{
"phrase_key": "be subject to",
"phrase": "be subject to",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_subject_to_1",
"meaning_zh": "受制於",
"example_en": "Prices are subject to change.",
"example_zh": "價格可能變動。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "subject"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be subject to",
"kind": "base"
},
{
"form_key": "am subject to",
"kind": "be_present"
},
{
"form_key": "is subject to",
"kind": "be_present"
},
{
"form_key": "are subject to",
"kind": "be_present"
},
{
"form_key": "was subject to",
"kind": "be_past"
},
{
"form_key": "were subject to",
"kind": "be_past"
},
{
"form_key": "been subject to",
"kind": "be_past"
},
{
"form_key": "being subject to",
"kind": "ing"
}
]
},
{
"phrase_key": "be suitable for",
"phrase": "be suitable for",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "be_suitable_for_1",
"meaning_zh": "適合",
"example_en": "This movie is suitable for children.",
"example_zh": "這部電影適合小孩看。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "suitable"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be suitable for",
"kind": "base"
},
{
"form_key": "am suitable for",
"kind": "be_present"
},
{
"form_key": "is suitable for",
"kind": "be_present"
},
{
"form_key": "are suitable for",
"kind": "be_present"
},
{
"form_key": "was suitable for",
"kind": "be_past"
},
{
"form_key": "were suitable for",
"kind": "be_past"
},
{
"form_key": "been suitable for",
"kind": "be_past"
},
{
"form_key": "being suitable for",
"kind": "ing"
}
]
},
{
"phrase_key": "be superior to",
"phrase": "be superior to",
"type": "adjective_preposition",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "be_superior_to_1",
"meaning_zh": "優於",
"example_en": "This model is superior to the old one.",
"example_zh": "這款比舊款優秀。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "superior"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be superior to",
"kind": "base"
},
{
"form_key": "am superior to",
"kind": "be_present"
},
{
"form_key": "is superior to",
"kind": "be_present"
},
{
"form_key": "are superior to",
"kind": "be_present"
},
{
"form_key": "was superior to",
"kind": "be_past"
},
{
"form_key": "were superior to",
"kind": "be_past"
},
{
"form_key": "been superior to",
"kind": "be_past"
},
{
"form_key": "being superior to",
"kind": "ing"
}
]
},
{
"phrase_key": "be sure of",
"phrase": "be sure of",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_sure_of_1",
"meaning_zh": "確定",
"example_en": "I am sure of the date.",
"example_zh": "我確定是這個日期。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "sure"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be sure of",
"kind": "base"
},
{
"form_key": "am sure of",
"kind": "be_present"
},
{
"form_key": "is sure of",
"kind": "be_present"
},
{
"form_key": "are sure of",
"kind": "be_present"
},
{
"form_key": "was sure of",
"kind": "be_past"
},
{
"form_key": "were sure of",
"kind": "be_past"
},
{
"form_key": "been sure of",
"kind": "be_past"
},
{
"form_key": "being sure of",
"kind": "ing"
}
]
},
{
"phrase_key": "be surprised at",
"phrase": "be surprised at",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_surprised_at_1",
"meaning_zh": "對…驚訝",
"example_en": "I was surprised at the price.",
"example_zh": "那個價格讓我很驚訝。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "surprised"
},
{
"seq": 2,
"role": "preposition",
"text": "at"
}
],
"forms": [
{
"form_key": "be surprised at",
"kind": "base"
},
{
"form_key": "am surprised at",
"kind": "be_present"
},
{
"form_key": "is surprised at",
"kind": "be_present"
},
{
"form_key": "are surprised at",
"kind": "be_present"
},
{
"form_key": "was surprised at",
"kind": "be_past"
},
{
"form_key": "were surprised at",
"kind": "be_past"
},
{
"form_key": "been surprised at",
"kind": "be_past"
},
{
"form_key": "being surprised at",
"kind": "ing"
}
]
},
{
"phrase_key": "be suspicious of",
"phrase": "be suspicious of",
"type": "adjective_preposition",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "be_suspicious_of_1",
"meaning_zh": "懷疑",
"example_en": "The dog is suspicious of strangers.",
"example_zh": "那隻狗對陌生人很警戒。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "suspicious"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be suspicious of",
"kind": "base"
},
{
"form_key": "am suspicious of",
"kind": "be_present"
},
{
"form_key": "is suspicious of",
"kind": "be_present"
},
{
"form_key": "are suspicious of",
"kind": "be_present"
},
{
"form_key": "was suspicious of",
"kind": "be_past"
},
{
"form_key": "were suspicious of",
"kind": "be_past"
},
{
"form_key": "been suspicious of",
"kind": "be_past"
},
{
"form_key": "being suspicious of",
"kind": "ing"
}
]
},
{
"phrase_key": "be used to",
"phrase": "be used to",
"type": "adjective_preposition",
"separable": false,
"level": 3,
"note_zh": "to 後面接名詞或 V-ing；跟 used to（以前常常）不一樣",
"sense_id": "be_used_to_1",
"meaning_zh": "習慣於",
"example_en": "She is used to getting up early.",
"example_zh": "她習慣早起。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "used"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "be used to",
"kind": "base"
},
{
"form_key": "am used to",
"kind": "be_present"
},
{
"form_key": "is used to",
"kind": "be_present"
},
{
"form_key": "are used to",
"kind": "be_present"
},
{
"form_key": "was used to",
"kind": "be_past"
},
{
"form_key": "were used to",
"kind": "be_past"
},
{
"form_key": "been used to",
"kind": "be_past"
},
{
"form_key": "being used to",
"kind": "ing"
}
]
},
{
"phrase_key": "be useful for",
"phrase": "be useful for",
"type": "adjective_preposition",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "be_useful_for_1",
"meaning_zh": "對…有用",
"example_en": "This app is useful for learning words.",
"example_zh": "這個 App 對學單字很有用。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "useful"
},
{
"seq": 2,
"role": "preposition",
"text": "for"
}
],
"forms": [
{
"form_key": "be useful for",
"kind": "base"
},
{
"form_key": "am useful for",
"kind": "be_present"
},
{
"form_key": "is useful for",
"kind": "be_present"
},
{
"form_key": "are useful for",
"kind": "be_present"
},
{
"form_key": "was useful for",
"kind": "be_past"
},
{
"form_key": "were useful for",
"kind": "be_past"
},
{
"form_key": "been useful for",
"kind": "be_past"
},
{
"form_key": "being useful for",
"kind": "ing"
}
]
},
{
"phrase_key": "be worthy of",
"phrase": "be worthy of",
"type": "adjective_preposition",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "be_worthy_of_1",
"meaning_zh": "值得",
"example_en": "Her effort is worthy of praise.",
"example_zh": "她的努力值得稱讚。",
"components": [
{
"seq": 1,
"role": "adjective",
"text": "worthy"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "be worthy of",
"kind": "base"
},
{
"form_key": "am worthy of",
"kind": "be_present"
},
{
"form_key": "is worthy of",
"kind": "be_present"
},
{
"form_key": "are worthy of",
"kind": "be_present"
},
{
"form_key": "was worthy of",
"kind": "be_past"
},
{
"form_key": "were worthy of",
"kind": "be_past"
},
{
"form_key": "been worthy of",
"kind": "be_past"
},
{
"form_key": "being worthy of",
"kind": "ing"
}
]
},
{
"phrase_key": "catch fire",
"phrase": "catch fire",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "catch_fire_1",
"meaning_zh": "著火",
"example_en": "The curtains caught fire.",
"example_zh": "窗簾著火了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "catch"
},
{
"seq": 2,
"role": "noun",
"text": "fire"
}
],
"forms": [
{
"form_key": "catch fire",
"kind": "base"
},
{
"form_key": "catches fire",
"kind": "third"
},
{
"form_key": "catching fire",
"kind": "ing"
},
{
"form_key": "caught fire",
"kind": "past"
}
]
},
{
"phrase_key": "catch sight of",
"phrase": "catch sight of",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "catch_sight_of_1",
"meaning_zh": "瞥見",
"example_en": "I caught sight of a deer.",
"example_zh": "我瞥見一隻鹿。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "catch"
},
{
"seq": 2,
"role": "noun",
"text": "sight of"
}
],
"forms": [
{
"form_key": "catch sight of",
"kind": "base"
},
{
"form_key": "catches sight of",
"kind": "third"
},
{
"form_key": "catching sight of",
"kind": "ing"
},
{
"form_key": "caught sight of",
"kind": "past"
}
]
},
{
"phrase_key": "come true",
"phrase": "come true",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "come_true_1",
"meaning_zh": "成真",
"example_en": "Her dream came true.",
"example_zh": "她的夢想成真了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "come"
},
{
"seq": 2,
"role": "noun",
"text": "true"
}
],
"forms": [
{
"form_key": "come true",
"kind": "base"
},
{
"form_key": "comes true",
"kind": "third"
},
{
"form_key": "coming true",
"kind": "ing"
},
{
"form_key": "came true",
"kind": "past"
}
]
},
{
"phrase_key": "draw attention",
"phrase": "draw attention",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "draw_attention_1",
"meaning_zh": "引起注意",
"example_en": "The sign drew attention from drivers.",
"example_zh": "那個招牌引起駕駛的注意。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "draw"
},
{
"seq": 2,
"role": "noun",
"text": "attention"
}
],
"forms": [
{
"form_key": "draw attention",
"kind": "base"
},
{
"form_key": "draws attention",
"kind": "third"
},
{
"form_key": "drawing attention",
"kind": "ing"
},
{
"form_key": "drew attention",
"kind": "past"
},
{
"form_key": "drawn attention",
"kind": "past"
}
]
},
{
"phrase_key": "draw a conclusion",
"phrase": "draw a conclusion",
"type": "collocation",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "draw_a_conclusion_1",
"meaning_zh": "下結論",
"example_en": "It is too early to draw a conclusion.",
"example_zh": "現在下結論還太早。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "draw"
},
{
"seq": 2,
"role": "noun",
"text": "a conclusion"
}
],
"forms": [
{
"form_key": "draw a conclusion",
"kind": "base"
},
{
"form_key": "draws a conclusion",
"kind": "third"
},
{
"form_key": "drawing a conclusion",
"kind": "ing"
},
{
"form_key": "drew a conclusion",
"kind": "past"
},
{
"form_key": "drawn a conclusion",
"kind": "past"
}
]
},
{
"phrase_key": "fall asleep",
"phrase": "fall asleep",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "fall_asleep_1",
"meaning_zh": "睡著",
"example_en": "I fell asleep on the sofa.",
"example_zh": "我在沙發上睡著了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "noun",
"text": "asleep"
}
],
"forms": [
{
"form_key": "fall asleep",
"kind": "base"
},
{
"form_key": "falls asleep",
"kind": "third"
},
{
"form_key": "falling asleep",
"kind": "ing"
},
{
"form_key": "fell asleep",
"kind": "past"
},
{
"form_key": "fallen asleep",
"kind": "past"
}
]
},
{
"phrase_key": "fall in love",
"phrase": "fall in love",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "fall_in_love_1",
"meaning_zh": "墜入愛河",
"example_en": "They fell in love in college.",
"example_zh": "他們在大學時相愛。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "fall"
},
{
"seq": 2,
"role": "noun",
"text": "in love"
}
],
"forms": [
{
"form_key": "fall in love",
"kind": "base"
},
{
"form_key": "falls in love",
"kind": "third"
},
{
"form_key": "falling in love",
"kind": "ing"
},
{
"form_key": "fell in love",
"kind": "past"
},
{
"form_key": "fallen in love",
"kind": "past"
}
]
},
{
"phrase_key": "feel free",
"phrase": "feel free",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "feel_free_1",
"meaning_zh": "儘管",
"example_en": "Feel free to ask questions.",
"example_zh": "有問題儘管問。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "feel"
},
{
"seq": 2,
"role": "noun",
"text": "free"
}
],
"forms": [
{
"form_key": "feel free",
"kind": "base"
},
{
"form_key": "feels free",
"kind": "third"
},
{
"form_key": "feeling free",
"kind": "ing"
},
{
"form_key": "felt free",
"kind": "past"
}
]
},
{
"phrase_key": "get dressed",
"phrase": "get dressed",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_dressed_1",
"meaning_zh": "穿衣服",
"example_en": "Get dressed or we will be late.",
"example_zh": "快換衣服，不然會遲到。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "dressed"
}
],
"forms": [
{
"form_key": "get dressed",
"kind": "base"
},
{
"form_key": "gets dressed",
"kind": "third"
},
{
"form_key": "getting dressed",
"kind": "ing"
},
{
"form_key": "got dressed",
"kind": "past"
},
{
"form_key": "gotten dressed",
"kind": "past"
}
]
},
{
"phrase_key": "get lost",
"phrase": "get lost",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_lost_1",
"meaning_zh": "迷路",
"example_en": "We got lost in the old town.",
"example_zh": "我們在舊城區迷路了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "lost"
}
],
"forms": [
{
"form_key": "get lost",
"kind": "base"
},
{
"form_key": "gets lost",
"kind": "third"
},
{
"form_key": "getting lost",
"kind": "ing"
},
{
"form_key": "got lost",
"kind": "past"
},
{
"form_key": "gotten lost",
"kind": "past"
}
]
},
{
"phrase_key": "get married",
"phrase": "get married",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_married_1",
"meaning_zh": "結婚",
"example_en": "They will get married in May.",
"example_zh": "他們五月要結婚。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "married"
}
],
"forms": [
{
"form_key": "get married",
"kind": "base"
},
{
"form_key": "gets married",
"kind": "third"
},
{
"form_key": "getting married",
"kind": "ing"
},
{
"form_key": "got married",
"kind": "past"
},
{
"form_key": "gotten married",
"kind": "past"
}
]
},
{
"phrase_key": "get ready",
"phrase": "get ready",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "get_ready_1",
"meaning_zh": "準備好",
"example_en": "Get ready for bed.",
"example_zh": "準備睡覺了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "ready"
}
],
"forms": [
{
"form_key": "get ready",
"kind": "base"
},
{
"form_key": "gets ready",
"kind": "third"
},
{
"form_key": "getting ready",
"kind": "ing"
},
{
"form_key": "got ready",
"kind": "past"
},
{
"form_key": "gotten ready",
"kind": "past"
}
]
},
{
"phrase_key": "get rid of",
"phrase": "get rid of",
"type": "collocation",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "get_rid_of_1",
"meaning_zh": "擺脫",
"example_en": "I want to get rid of this old sofa.",
"example_zh": "我想把這張舊沙發處理掉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "rid of"
}
],
"forms": [
{
"form_key": "get rid of",
"kind": "base"
},
{
"form_key": "gets rid of",
"kind": "third"
},
{
"form_key": "getting rid of",
"kind": "ing"
},
{
"form_key": "got rid of",
"kind": "past"
},
{
"form_key": "gotten rid of",
"kind": "past"
}
]
},
{
"phrase_key": "get used to",
"phrase": "get used to",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "get_used_to_1",
"meaning_zh": "逐漸習慣",
"example_en": "You will get used to the noise.",
"example_zh": "你會習慣這個噪音的。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "get"
},
{
"seq": 2,
"role": "noun",
"text": "used to"
}
],
"forms": [
{
"form_key": "get used to",
"kind": "base"
},
{
"form_key": "gets used to",
"kind": "third"
},
{
"form_key": "getting used to",
"kind": "ing"
},
{
"form_key": "got used to",
"kind": "past"
},
{
"form_key": "gotten used to",
"kind": "past"
}
]
},
{
"phrase_key": "give birth",
"phrase": "give birth",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "give_birth_1",
"meaning_zh": "生產",
"example_en": "The cat gave birth to four kittens.",
"example_zh": "那隻貓生了四隻小貓。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "give"
},
{
"seq": 2,
"role": "noun",
"text": "birth"
}
],
"forms": [
{
"form_key": "give birth",
"kind": "base"
},
{
"form_key": "gives birth",
"kind": "third"
},
{
"form_key": "giving birth",
"kind": "ing"
},
{
"form_key": "gave birth",
"kind": "past"
},
{
"form_key": "given birth",
"kind": "past"
}
]
},
{
"phrase_key": "give rise to",
"phrase": "give rise to",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "give_rise_to_1",
"meaning_zh": "引起",
"example_en": "The policy gave rise to protests.",
"example_zh": "這項政策引發了抗議。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "give"
},
{
"seq": 2,
"role": "noun",
"text": "rise to"
}
],
"forms": [
{
"form_key": "give rise to",
"kind": "base"
},
{
"form_key": "gives rise to",
"kind": "third"
},
{
"form_key": "giving rise to",
"kind": "ing"
},
{
"form_key": "gave rise to",
"kind": "past"
},
{
"form_key": "given rise to",
"kind": "past"
}
]
},
{
"phrase_key": "go bankrupt",
"phrase": "go bankrupt",
"type": "collocation",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "go_bankrupt_1",
"meaning_zh": "破產",
"example_en": "The airline went bankrupt.",
"example_zh": "那家航空公司破產了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "noun",
"text": "bankrupt"
}
],
"forms": [
{
"form_key": "go bankrupt",
"kind": "base"
},
{
"form_key": "goes bankrupt",
"kind": "third"
},
{
"form_key": "going bankrupt",
"kind": "ing"
},
{
"form_key": "went bankrupt",
"kind": "past"
},
{
"form_key": "gone bankrupt",
"kind": "past"
}
]
},
{
"phrase_key": "go crazy",
"phrase": "go crazy",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "go_crazy_1",
"meaning_zh": "發瘋",
"example_en": "The fans went crazy when he scored.",
"example_zh": "他得分時球迷都瘋了。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "go"
},
{
"seq": 2,
"role": "noun",
"text": "crazy"
}
],
"forms": [
{
"form_key": "go crazy",
"kind": "base"
},
{
"form_key": "goes crazy",
"kind": "third"
},
{
"form_key": "going crazy",
"kind": "ing"
},
{
"form_key": "went crazy",
"kind": "past"
},
{
"form_key": "gone crazy",
"kind": "past"
}
]
},
{
"phrase_key": "keep an eye on",
"phrase": "keep an eye on",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "keep_an_eye_on_1",
"meaning_zh": "留意",
"example_en": "Can you keep an eye on my bag?",
"example_zh": "你可以幫我看一下包包嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "noun",
"text": "an eye on"
}
],
"forms": [
{
"form_key": "keep an eye on",
"kind": "base"
},
{
"form_key": "keeps an eye on",
"kind": "third"
},
{
"form_key": "keeping an eye on",
"kind": "ing"
},
{
"form_key": "kept an eye on",
"kind": "past"
}
]
},
{
"phrase_key": "keep in mind",
"phrase": "keep in mind",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "keep_in_mind_1",
"meaning_zh": "記住",
"example_en": "Keep in mind that the store closes early.",
"example_zh": "記得那家店很早關。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "noun",
"text": "in mind"
}
],
"forms": [
{
"form_key": "keep in mind",
"kind": "base"
},
{
"form_key": "keeps in mind",
"kind": "third"
},
{
"form_key": "keeping in mind",
"kind": "ing"
},
{
"form_key": "kept in mind",
"kind": "past"
}
]
},
{
"phrase_key": "keep in touch",
"phrase": "keep in touch",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "keep_in_touch_1",
"meaning_zh": "保持聯絡",
"example_en": "Let's keep in touch.",
"example_zh": "我們保持聯絡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "noun",
"text": "in touch"
}
],
"forms": [
{
"form_key": "keep in touch",
"kind": "base"
},
{
"form_key": "keeps in touch",
"kind": "third"
},
{
"form_key": "keeping in touch",
"kind": "ing"
},
{
"form_key": "kept in touch",
"kind": "past"
}
]
},
{
"phrase_key": "keep track of",
"phrase": "keep track of",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "keep_track_of_1",
"meaning_zh": "掌握",
"example_en": "I use an app to keep track of my spending.",
"example_zh": "我用 App 記錄花費。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "keep"
},
{
"seq": 2,
"role": "noun",
"text": "track of"
}
],
"forms": [
{
"form_key": "keep track of",
"kind": "base"
},
{
"form_key": "keeps track of",
"kind": "third"
},
{
"form_key": "keeping track of",
"kind": "ing"
},
{
"form_key": "kept track of",
"kind": "past"
}
]
},
{
"phrase_key": "lose control",
"phrase": "lose control",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "lose_control_1",
"meaning_zh": "失控",
"example_en": "The driver lost control on the ice.",
"example_zh": "駕駛在冰上失控。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lose"
},
{
"seq": 2,
"role": "noun",
"text": "control"
}
],
"forms": [
{
"form_key": "lose control",
"kind": "base"
},
{
"form_key": "loses control",
"kind": "third"
},
{
"form_key": "losing control",
"kind": "ing"
},
{
"form_key": "lost control",
"kind": "past"
}
]
},
{
"phrase_key": "lose face",
"phrase": "lose face",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "lose_face_1",
"meaning_zh": "丟臉",
"example_en": "He didn't want to lose face in front of his friends.",
"example_zh": "他不想在朋友面前丟臉。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lose"
},
{
"seq": 2,
"role": "noun",
"text": "face"
}
],
"forms": [
{
"form_key": "lose face",
"kind": "base"
},
{
"form_key": "loses face",
"kind": "third"
},
{
"form_key": "losing face",
"kind": "ing"
},
{
"form_key": "lost face",
"kind": "past"
}
]
},
{
"phrase_key": "lose weight",
"phrase": "lose weight",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "lose_weight_1",
"meaning_zh": "減重",
"example_en": "She lost weight by walking every day.",
"example_zh": "她靠每天走路減重。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lose"
},
{
"seq": 2,
"role": "noun",
"text": "weight"
}
],
"forms": [
{
"form_key": "lose weight",
"kind": "base"
},
{
"form_key": "loses weight",
"kind": "third"
},
{
"form_key": "losing weight",
"kind": "ing"
},
{
"form_key": "lost weight",
"kind": "past"
}
]
},
{
"phrase_key": "lose sight of",
"phrase": "lose sight of",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "lose_sight_of_1",
"meaning_zh": "忽略；看不見",
"example_en": "Don't lose sight of your goal.",
"example_zh": "別忘了你的目標。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "lose"
},
{
"seq": 2,
"role": "noun",
"text": "sight of"
}
],
"forms": [
{
"form_key": "lose sight of",
"kind": "base"
},
{
"form_key": "loses sight of",
"kind": "third"
},
{
"form_key": "losing sight of",
"kind": "ing"
},
{
"form_key": "lost sight of",
"kind": "past"
}
]
},
{
"phrase_key": "make an effort",
"phrase": "make an effort",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "make_an_effort_1",
"meaning_zh": "努力",
"example_en": "He made an effort to be on time.",
"example_zh": "他努力準時到。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "an effort"
}
],
"forms": [
{
"form_key": "make an effort",
"kind": "base"
},
{
"form_key": "makes an effort",
"kind": "third"
},
{
"form_key": "making an effort",
"kind": "ing"
},
{
"form_key": "made an effort",
"kind": "past"
}
]
},
{
"phrase_key": "make fun of",
"phrase": "make fun of",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_fun_of_1",
"meaning_zh": "取笑",
"example_en": "Don't make fun of his accent.",
"example_zh": "不要取笑他的口音。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "fun of"
}
],
"forms": [
{
"form_key": "make fun of",
"kind": "base"
},
{
"form_key": "makes fun of",
"kind": "third"
},
{
"form_key": "making fun of",
"kind": "ing"
},
{
"form_key": "made fun of",
"kind": "past"
}
]
},
{
"phrase_key": "make money",
"phrase": "make money",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_money_1",
"meaning_zh": "賺錢",
"example_en": "He makes money by teaching piano.",
"example_zh": "他靠教鋼琴賺錢。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "money"
}
],
"forms": [
{
"form_key": "make money",
"kind": "base"
},
{
"form_key": "makes money",
"kind": "third"
},
{
"form_key": "making money",
"kind": "ing"
},
{
"form_key": "made money",
"kind": "past"
}
]
},
{
"phrase_key": "make noise",
"phrase": "make noise",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_noise_1",
"meaning_zh": "製造噪音",
"example_en": "Please don't make noise in the library.",
"example_zh": "請不要在圖書館製造噪音。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "noise"
}
],
"forms": [
{
"form_key": "make noise",
"kind": "base"
},
{
"form_key": "makes noise",
"kind": "third"
},
{
"form_key": "making noise",
"kind": "ing"
},
{
"form_key": "made noise",
"kind": "past"
}
]
},
{
"phrase_key": "make room",
"phrase": "make room",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_room_1",
"meaning_zh": "騰出空間",
"example_en": "Can you make room for one more?",
"example_zh": "可以再挪個位置給一個人嗎？",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "room"
}
],
"forms": [
{
"form_key": "make room",
"kind": "base"
},
{
"form_key": "makes room",
"kind": "third"
},
{
"form_key": "making room",
"kind": "ing"
},
{
"form_key": "made room",
"kind": "past"
}
]
},
{
"phrase_key": "make sense",
"phrase": "make sense",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "make_sense_1",
"meaning_zh": "說得通",
"example_en": "This sentence doesn't make sense.",
"example_zh": "這句話說不通。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "sense"
}
],
"forms": [
{
"form_key": "make sense",
"kind": "base"
},
{
"form_key": "makes sense",
"kind": "third"
},
{
"form_key": "making sense",
"kind": "ing"
},
{
"form_key": "made sense",
"kind": "past"
}
]
},
{
"phrase_key": "make sure",
"phrase": "make sure",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_sure_1",
"meaning_zh": "確定",
"example_en": "Make sure you lock the door.",
"example_zh": "記得確定門有鎖。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "sure"
}
],
"forms": [
{
"form_key": "make sure",
"kind": "base"
},
{
"form_key": "makes sure",
"kind": "third"
},
{
"form_key": "making sure",
"kind": "ing"
},
{
"form_key": "made sure",
"kind": "past"
}
]
},
{
"phrase_key": "make use of",
"phrase": "make use of",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_use_of_1",
"meaning_zh": "利用",
"example_en": "Make use of your free time.",
"example_zh": "善用你的空閒時間。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "use of"
}
],
"forms": [
{
"form_key": "make use of",
"kind": "base"
},
{
"form_key": "makes use of",
"kind": "third"
},
{
"form_key": "making use of",
"kind": "ing"
},
{
"form_key": "made use of",
"kind": "past"
}
]
},
{
"phrase_key": "make way",
"phrase": "make way",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "make_way_1",
"meaning_zh": "讓路",
"example_en": "Cars must make way for the ambulance.",
"example_zh": "車輛必須讓路給救護車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "make"
},
{
"seq": 2,
"role": "noun",
"text": "way"
}
],
"forms": [
{
"form_key": "make way",
"kind": "base"
},
{
"form_key": "makes way",
"kind": "third"
},
{
"form_key": "making way",
"kind": "ing"
},
{
"form_key": "made way",
"kind": "past"
}
]
},
{
"phrase_key": "pay a visit",
"phrase": "pay a visit",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "pay_a_visit_1",
"meaning_zh": "拜訪",
"example_en": "We should pay a visit to grandma.",
"example_zh": "我們應該去看看阿嬤。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "pay"
},
{
"seq": 2,
"role": "noun",
"text": "a visit"
}
],
"forms": [
{
"form_key": "pay a visit",
"kind": "base"
},
{
"form_key": "pays a visit",
"kind": "third"
},
{
"form_key": "paying a visit",
"kind": "ing"
},
{
"form_key": "paid a visit",
"kind": "past"
}
]
},
{
"phrase_key": "play a role",
"phrase": "play a role",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "play_a_role_1",
"meaning_zh": "扮演角色",
"example_en": "Diet plays a role in health.",
"example_zh": "飲食對健康有影響。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "play"
},
{
"seq": 2,
"role": "noun",
"text": "a role"
}
],
"forms": [
{
"form_key": "play a role",
"kind": "base"
},
{
"form_key": "plays a role",
"kind": "third"
},
{
"form_key": "playing a role",
"kind": "ing"
},
{
"form_key": "played a role",
"kind": "past"
}
]
},
{
"phrase_key": "put pressure on",
"phrase": "put pressure on",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "put_pressure_on_1",
"meaning_zh": "施壓",
"example_en": "Don't put pressure on the kids.",
"example_zh": "不要給小孩壓力。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "put"
},
{
"seq": 2,
"role": "noun",
"text": "pressure on"
}
],
"forms": [
{
"form_key": "put pressure on",
"kind": "base"
},
{
"form_key": "puts pressure on",
"kind": "third"
},
{
"form_key": "putting pressure on",
"kind": "ing"
}
]
},
{
"phrase_key": "set fire to",
"phrase": "set fire to",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "set_fire_to_1",
"meaning_zh": "放火燒",
"example_en": "Someone set fire to the car.",
"example_zh": "有人放火燒那台車。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "set"
},
{
"seq": 2,
"role": "noun",
"text": "fire to"
}
],
"forms": [
{
"form_key": "set fire to",
"kind": "base"
},
{
"form_key": "sets fire to",
"kind": "third"
},
{
"form_key": "setting fire to",
"kind": "ing"
}
]
},
{
"phrase_key": "take a chance",
"phrase": "take a chance",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_a_chance_1",
"meaning_zh": "冒險",
"example_en": "I decided to take a chance and apply.",
"example_zh": "我決定賭一把去申請。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "a chance"
}
],
"forms": [
{
"form_key": "take a chance",
"kind": "base"
},
{
"form_key": "takes a chance",
"kind": "third"
},
{
"form_key": "taking a chance",
"kind": "ing"
},
{
"form_key": "took a chance",
"kind": "past"
},
{
"form_key": "taken a chance",
"kind": "past"
}
]
},
{
"phrase_key": "take a look",
"phrase": "take a look",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_a_look_1",
"meaning_zh": "看一看",
"example_en": "Take a look at this photo.",
"example_zh": "看一下這張照片。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "a look"
}
],
"forms": [
{
"form_key": "take a look",
"kind": "base"
},
{
"form_key": "takes a look",
"kind": "third"
},
{
"form_key": "taking a look",
"kind": "ing"
},
{
"form_key": "took a look",
"kind": "past"
},
{
"form_key": "taken a look",
"kind": "past"
}
]
},
{
"phrase_key": "take a nap",
"phrase": "take a nap",
"type": "collocation",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "take_a_nap_1",
"meaning_zh": "小睡",
"example_en": "Grandpa takes a nap after lunch.",
"example_zh": "阿公午餐後會小睡。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "a nap"
}
],
"forms": [
{
"form_key": "take a nap",
"kind": "base"
},
{
"form_key": "takes a nap",
"kind": "third"
},
{
"form_key": "taking a nap",
"kind": "ing"
},
{
"form_key": "took a nap",
"kind": "past"
},
{
"form_key": "taken a nap",
"kind": "past"
}
]
},
{
"phrase_key": "take a risk",
"phrase": "take a risk",
"type": "collocation",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "take_a_risk_1",
"meaning_zh": "冒險",
"example_en": "You have to take a risk sometimes.",
"example_zh": "有時候你得冒個險。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "a risk"
}
],
"forms": [
{
"form_key": "take a risk",
"kind": "base"
},
{
"form_key": "takes a risk",
"kind": "third"
},
{
"form_key": "taking a risk",
"kind": "ing"
},
{
"form_key": "took a risk",
"kind": "past"
},
{
"form_key": "taken a risk",
"kind": "past"
}
]
},
{
"phrase_key": "take a seat",
"phrase": "take a seat",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_a_seat_1",
"meaning_zh": "就座",
"example_en": "Please take a seat.",
"example_zh": "請坐。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "a seat"
}
],
"forms": [
{
"form_key": "take a seat",
"kind": "base"
},
{
"form_key": "takes a seat",
"kind": "third"
},
{
"form_key": "taking a seat",
"kind": "ing"
},
{
"form_key": "took a seat",
"kind": "past"
},
{
"form_key": "taken a seat",
"kind": "past"
}
]
},
{
"phrase_key": "take action",
"phrase": "take action",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_action_1",
"meaning_zh": "採取行動",
"example_en": "We must take action now.",
"example_zh": "我們現在就必須採取行動。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "action"
}
],
"forms": [
{
"form_key": "take action",
"kind": "base"
},
{
"form_key": "takes action",
"kind": "third"
},
{
"form_key": "taking action",
"kind": "ing"
},
{
"form_key": "took action",
"kind": "past"
},
{
"form_key": "taken action",
"kind": "past"
}
]
},
{
"phrase_key": "take charge of",
"phrase": "take charge of",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "take_charge_of_1",
"meaning_zh": "負責",
"example_en": "She took charge of the project.",
"example_zh": "她負責起這個案子。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "charge of"
}
],
"forms": [
{
"form_key": "take charge of",
"kind": "base"
},
{
"form_key": "takes charge of",
"kind": "third"
},
{
"form_key": "taking charge of",
"kind": "ing"
},
{
"form_key": "took charge of",
"kind": "past"
},
{
"form_key": "taken charge of",
"kind": "past"
}
]
},
{
"phrase_key": "take notes",
"phrase": "take notes",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_notes_1",
"meaning_zh": "做筆記",
"example_en": "Students take notes in class.",
"example_zh": "學生上課做筆記。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "notes"
}
],
"forms": [
{
"form_key": "take notes",
"kind": "base"
},
{
"form_key": "takes notes",
"kind": "third"
},
{
"form_key": "taking notes",
"kind": "ing"
},
{
"form_key": "took notes",
"kind": "past"
},
{
"form_key": "taken notes",
"kind": "past"
}
]
},
{
"phrase_key": "take pride in",
"phrase": "take pride in",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "take_pride_in_1",
"meaning_zh": "以…自豪",
"example_en": "She takes pride in her work.",
"example_zh": "她以自己的工作為榮。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "pride in"
}
],
"forms": [
{
"form_key": "take pride in",
"kind": "base"
},
{
"form_key": "takes pride in",
"kind": "third"
},
{
"form_key": "taking pride in",
"kind": "ing"
},
{
"form_key": "took pride in",
"kind": "past"
},
{
"form_key": "taken pride in",
"kind": "past"
}
]
},
{
"phrase_key": "take responsibility",
"phrase": "take responsibility",
"type": "collocation",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "take_responsibility_1",
"meaning_zh": "負起責任",
"example_en": "You must take responsibility for this.",
"example_zh": "你必須為這件事負責。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "responsibility"
}
],
"forms": [
{
"form_key": "take responsibility",
"kind": "base"
},
{
"form_key": "takes responsibility",
"kind": "third"
},
{
"form_key": "taking responsibility",
"kind": "ing"
},
{
"form_key": "took responsibility",
"kind": "past"
},
{
"form_key": "taken responsibility",
"kind": "past"
}
]
},
{
"phrase_key": "take time",
"phrase": "take time",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_time_1",
"meaning_zh": "花時間",
"example_en": "Good friendships take time.",
"example_zh": "好的友情需要時間。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "time"
}
],
"forms": [
{
"form_key": "take time",
"kind": "base"
},
{
"form_key": "takes time",
"kind": "third"
},
{
"form_key": "taking time",
"kind": "ing"
},
{
"form_key": "took time",
"kind": "past"
},
{
"form_key": "taken time",
"kind": "past"
}
]
},
{
"phrase_key": "take turns",
"phrase": "take turns",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "take_turns_1",
"meaning_zh": "輪流",
"example_en": "We take turns cooking.",
"example_zh": "我們輪流煮飯。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "take"
},
{
"seq": 2,
"role": "noun",
"text": "turns"
}
],
"forms": [
{
"form_key": "take turns",
"kind": "base"
},
{
"form_key": "takes turns",
"kind": "third"
},
{
"form_key": "taking turns",
"kind": "ing"
},
{
"form_key": "took turns",
"kind": "past"
},
{
"form_key": "taken turns",
"kind": "past"
}
]
},
{
"phrase_key": "tell a lie",
"phrase": "tell a lie",
"type": "collocation",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "tell_a_lie_1",
"meaning_zh": "說謊",
"example_en": "He would never tell a lie.",
"example_zh": "他絕不會說謊。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tell"
},
{
"seq": 2,
"role": "noun",
"text": "a lie"
}
],
"forms": [
{
"form_key": "tell a lie",
"kind": "base"
},
{
"form_key": "tells a lie",
"kind": "third"
},
{
"form_key": "telling a lie",
"kind": "ing"
},
{
"form_key": "told a lie",
"kind": "past"
}
]
},
{
"phrase_key": "tell the truth",
"phrase": "tell the truth",
"type": "collocation",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "tell_the_truth_1",
"meaning_zh": "說實話",
"example_en": "Please tell the truth.",
"example_zh": "請說實話。",
"components": [
{
"seq": 1,
"role": "verb",
"text": "tell"
},
{
"seq": 2,
"role": "noun",
"text": "the truth"
}
],
"forms": [
{
"form_key": "tell the truth",
"kind": "base"
},
{
"form_key": "tells the truth",
"kind": "third"
},
{
"form_key": "telling the truth",
"kind": "ing"
},
{
"form_key": "told the truth",
"kind": "past"
}
]
},
{
"phrase_key": "above all",
"phrase": "above all",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "above_all_1",
"meaning_zh": "最重要的是",
"example_en": "Above all, stay safe.",
"example_zh": "最重要的是注意安全。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "above"
},
{
"seq": 2,
"role": "noun",
"text": "all"
}
],
"forms": [
{
"form_key": "above all",
"kind": "base"
}
]
},
{
"phrase_key": "after all",
"phrase": "after all",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "after_all_1",
"meaning_zh": "畢竟",
"example_en": "He is just a child, after all.",
"example_zh": "畢竟他只是個孩子。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "after"
},
{
"seq": 2,
"role": "noun",
"text": "all"
}
],
"forms": [
{
"form_key": "after all",
"kind": "base"
}
]
},
{
"phrase_key": "ahead of",
"phrase": "ahead of",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "ahead_of_1",
"meaning_zh": "在…之前",
"example_en": "She finished ahead of me.",
"example_zh": "她比我早完成。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "ahead"
},
{
"seq": 2,
"role": "preposition",
"text": "of"
}
],
"forms": [
{
"form_key": "ahead of",
"kind": "base"
}
]
},
{
"phrase_key": "as a whole",
"phrase": "as a whole",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "as_a_whole_1",
"meaning_zh": "整體來說",
"example_en": "The class as a whole did well.",
"example_zh": "整體來說這班考得不錯。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "as"
},
{
"seq": 2,
"role": "noun",
"text": "a whole"
}
],
"forms": [
{
"form_key": "as a whole",
"kind": "base"
}
]
},
{
"phrase_key": "at all",
"phrase": "at all",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_all_1",
"meaning_zh": "（否定）一點也",
"example_en": "I don't like it at all.",
"example_zh": "我一點也不喜歡。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "all"
}
],
"forms": [
{
"form_key": "at all",
"kind": "base"
}
]
},
{
"phrase_key": "at ease",
"phrase": "at ease",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "at_ease_1",
"meaning_zh": "自在",
"example_en": "She makes everyone feel at ease.",
"example_zh": "她讓大家都很自在。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "ease"
}
],
"forms": [
{
"form_key": "at ease",
"kind": "base"
}
]
},
{
"phrase_key": "at hand",
"phrase": "at hand",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_hand_1",
"meaning_zh": "在手邊",
"example_en": "Keep a pen at hand.",
"example_zh": "手邊放一支筆。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "hand"
}
],
"forms": [
{
"form_key": "at hand",
"kind": "base"
}
]
},
{
"phrase_key": "at home",
"phrase": "at home",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_home_1",
"meaning_zh": "在家；自在",
"example_en": "I stayed at home all day.",
"example_zh": "我整天待在家。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "home"
}
],
"forms": [
{
"form_key": "at home",
"kind": "base"
}
]
},
{
"phrase_key": "at last",
"phrase": "at last",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_last_1",
"meaning_zh": "終於",
"example_en": "At last the rain stopped.",
"example_zh": "雨終於停了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "last"
}
],
"forms": [
{
"form_key": "at last",
"kind": "base"
}
]
},
{
"phrase_key": "at most",
"phrase": "at most",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_most_1",
"meaning_zh": "至多",
"example_en": "There were ten people at most.",
"example_zh": "最多十個人。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "most"
}
],
"forms": [
{
"form_key": "at most",
"kind": "base"
}
]
},
{
"phrase_key": "at once",
"phrase": "at once",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_once_1",
"meaning_zh": "立刻",
"example_en": "Come here at once.",
"example_zh": "馬上過來。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "once"
}
],
"forms": [
{
"form_key": "at once",
"kind": "base"
}
]
},
{
"phrase_key": "at present",
"phrase": "at present",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_present_1",
"meaning_zh": "目前",
"example_en": "At present, we have no plans.",
"example_zh": "目前我們沒有計畫。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "present"
}
],
"forms": [
{
"form_key": "at present",
"kind": "base"
}
]
},
{
"phrase_key": "at random",
"phrase": "at random",
"type": "prepositional_phrase",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "at_random_1",
"meaning_zh": "隨機",
"example_en": "He picked a name at random.",
"example_zh": "他隨機選了一個名字。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "random"
}
],
"forms": [
{
"form_key": "at random",
"kind": "base"
}
]
},
{
"phrase_key": "at risk",
"phrase": "at risk",
"type": "prepositional_phrase",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "at_risk_1",
"meaning_zh": "有風險",
"example_en": "Older people are more at risk.",
"example_zh": "長者的風險比較高。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "risk"
}
],
"forms": [
{
"form_key": "at risk",
"kind": "base"
}
]
},
{
"phrase_key": "at the moment",
"phrase": "at the moment",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_the_moment_1",
"meaning_zh": "此刻",
"example_en": "She is busy at the moment.",
"example_zh": "她此刻在忙。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "the moment"
}
],
"forms": [
{
"form_key": "at the moment",
"kind": "base"
}
]
},
{
"phrase_key": "at the same time",
"phrase": "at the same time",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_the_same_time_1",
"meaning_zh": "同時",
"example_en": "Everyone spoke at the same time.",
"example_zh": "大家同時開口說話。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "the same time"
}
],
"forms": [
{
"form_key": "at the same time",
"kind": "base"
}
]
},
{
"phrase_key": "at times",
"phrase": "at times",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "at_times_1",
"meaning_zh": "有時",
"example_en": "At times I miss my old school.",
"example_zh": "我有時候會想念以前的學校。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "at"
},
{
"seq": 2,
"role": "noun",
"text": "times"
}
],
"forms": [
{
"form_key": "at times",
"kind": "base"
}
]
},
{
"phrase_key": "by accident",
"phrase": "by accident",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "by_accident_1",
"meaning_zh": "意外地",
"example_en": "I deleted the file by accident.",
"example_zh": "我不小心刪了那個檔案。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "accident"
}
],
"forms": [
{
"form_key": "by accident",
"kind": "base"
}
]
},
{
"phrase_key": "by chance",
"phrase": "by chance",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_chance_1",
"meaning_zh": "碰巧",
"example_en": "We met by chance.",
"example_zh": "我們碰巧遇到。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "chance"
}
],
"forms": [
{
"form_key": "by chance",
"kind": "base"
}
]
},
{
"phrase_key": "by far",
"phrase": "by far",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_far_1",
"meaning_zh": "顯然最",
"example_en": "This is by far the best option.",
"example_zh": "這顯然是最好的選擇。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "far"
}
],
"forms": [
{
"form_key": "by far",
"kind": "base"
}
]
},
{
"phrase_key": "by hand",
"phrase": "by hand",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_hand_1",
"meaning_zh": "用手",
"example_en": "The letter was written by hand.",
"example_zh": "那封信是手寫的。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "hand"
}
],
"forms": [
{
"form_key": "by hand",
"kind": "base"
}
]
},
{
"phrase_key": "by heart",
"phrase": "by heart",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_heart_1",
"meaning_zh": "熟記",
"example_en": "I know the song by heart.",
"example_zh": "這首歌我背得起來。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "heart"
}
],
"forms": [
{
"form_key": "by heart",
"kind": "base"
}
]
},
{
"phrase_key": "by mistake",
"phrase": "by mistake",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_mistake_1",
"meaning_zh": "錯誤地",
"example_en": "I took your umbrella by mistake.",
"example_zh": "我拿錯你的雨傘了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "mistake"
}
],
"forms": [
{
"form_key": "by mistake",
"kind": "base"
}
]
},
{
"phrase_key": "by no means",
"phrase": "by no means",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "by_no_means_1",
"meaning_zh": "絕不",
"example_en": "The job is by no means easy.",
"example_zh": "這份工作絕不輕鬆。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "no means"
}
],
"forms": [
{
"form_key": "by no means",
"kind": "base"
}
]
},
{
"phrase_key": "by the way",
"phrase": "by the way",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_the_way_1",
"meaning_zh": "順帶一提",
"example_en": "By the way, have you eaten?",
"example_zh": "對了，你吃了嗎？",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "the way"
}
],
"forms": [
{
"form_key": "by the way",
"kind": "base"
}
]
},
{
"phrase_key": "by then",
"phrase": "by then",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "by_then_1",
"meaning_zh": "到那時",
"example_en": "I will be home by then.",
"example_zh": "到那時我會在家了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "by"
},
{
"seq": 2,
"role": "noun",
"text": "then"
}
],
"forms": [
{
"form_key": "by then",
"kind": "base"
}
]
},
{
"phrase_key": "due to",
"phrase": "due to",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "due_to_1",
"meaning_zh": "由於",
"example_en": "The flight was late due to fog.",
"example_zh": "班機因為起霧而延誤。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "due"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "due to",
"kind": "base"
}
]
},
{
"phrase_key": "for a while",
"phrase": "for a while",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_a_while_1",
"meaning_zh": "一會兒",
"example_en": "Let's rest for a while.",
"example_zh": "我們休息一會兒。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "a while"
}
],
"forms": [
{
"form_key": "for a while",
"kind": "base"
}
]
},
{
"phrase_key": "for free",
"phrase": "for free",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_free_1",
"meaning_zh": "免費",
"example_en": "Kids get in for free.",
"example_zh": "小孩免費入場。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "free"
}
],
"forms": [
{
"form_key": "for free",
"kind": "base"
}
]
},
{
"phrase_key": "for good",
"phrase": "for good",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_good_1",
"meaning_zh": "永久地",
"example_en": "He left the city for good.",
"example_zh": "他永遠離開了這座城市。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "good"
}
],
"forms": [
{
"form_key": "for good",
"kind": "base"
}
]
},
{
"phrase_key": "for instance",
"phrase": "for instance",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "for_instance_1",
"meaning_zh": "例如",
"example_en": "Some fruits, for instance mangoes, are very sweet.",
"example_zh": "有些水果很甜，例如芒果。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "instance"
}
],
"forms": [
{
"form_key": "for instance",
"kind": "base"
}
]
},
{
"phrase_key": "for now",
"phrase": "for now",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_now_1",
"meaning_zh": "目前先",
"example_en": "That's enough for now.",
"example_zh": "目前先這樣就夠了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "now"
}
],
"forms": [
{
"form_key": "for now",
"kind": "base"
}
]
},
{
"phrase_key": "for sale",
"phrase": "for sale",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_sale_1",
"meaning_zh": "待售",
"example_en": "The house is for sale.",
"example_zh": "那間房子待售。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "sale"
}
],
"forms": [
{
"form_key": "for sale",
"kind": "base"
}
]
},
{
"phrase_key": "for sure",
"phrase": "for sure",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "for_sure_1",
"meaning_zh": "肯定",
"example_en": "I will be there for sure.",
"example_zh": "我一定會到。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "for"
},
{
"seq": 2,
"role": "noun",
"text": "sure"
}
],
"forms": [
{
"form_key": "for sure",
"kind": "base"
}
]
},
{
"phrase_key": "from now on",
"phrase": "from now on",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "from_now_on_1",
"meaning_zh": "從現在起",
"example_en": "From now on, I will study every day.",
"example_zh": "從現在起我會每天讀書。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "from"
},
{
"seq": 2,
"role": "noun",
"text": "now on"
}
],
"forms": [
{
"form_key": "from now on",
"kind": "base"
}
]
},
{
"phrase_key": "from time to time",
"phrase": "from time to time",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "from_time_to_time_1",
"meaning_zh": "偶爾",
"example_en": "We meet from time to time.",
"example_zh": "我們偶爾會見面。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "from"
},
{
"seq": 2,
"role": "noun",
"text": "time to time"
}
],
"forms": [
{
"form_key": "from time to time",
"kind": "base"
}
]
},
{
"phrase_key": "in addition",
"phrase": "in addition",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_addition_1",
"meaning_zh": "此外",
"example_en": "In addition, lunch is included.",
"example_zh": "此外，還包含午餐。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "addition"
}
],
"forms": [
{
"form_key": "in addition",
"kind": "base"
}
]
},
{
"phrase_key": "in advance",
"phrase": "in advance",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_advance_1",
"meaning_zh": "事先",
"example_en": "Book your ticket in advance.",
"example_zh": "票要事先訂。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "advance"
}
],
"forms": [
{
"form_key": "in advance",
"kind": "base"
}
]
},
{
"phrase_key": "in case of",
"phrase": "in case of",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_case_of_1",
"meaning_zh": "萬一",
"example_en": "Use the stairs in case of fire.",
"example_zh": "萬一發生火災請走樓梯。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "case of"
}
],
"forms": [
{
"form_key": "in case of",
"kind": "base"
}
]
},
{
"phrase_key": "in charge of",
"phrase": "in charge of",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_charge_of_1",
"meaning_zh": "負責",
"example_en": "She is in charge of the kitchen.",
"example_zh": "她負責廚房。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "charge of"
}
],
"forms": [
{
"form_key": "in charge of",
"kind": "base"
}
]
},
{
"phrase_key": "in common",
"phrase": "in common",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_common_1",
"meaning_zh": "共同的",
"example_en": "We have a lot in common.",
"example_zh": "我們有很多共同點。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "common"
}
],
"forms": [
{
"form_key": "in common",
"kind": "base"
}
]
},
{
"phrase_key": "in danger",
"phrase": "in danger",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_danger_1",
"meaning_zh": "處於危險",
"example_en": "The animals are in danger.",
"example_zh": "這些動物處於危險中。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "danger"
}
],
"forms": [
{
"form_key": "in danger",
"kind": "base"
}
]
},
{
"phrase_key": "in detail",
"phrase": "in detail",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_detail_1",
"meaning_zh": "詳細地",
"example_en": "Please explain it in detail.",
"example_zh": "請詳細解釋。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "detail"
}
],
"forms": [
{
"form_key": "in detail",
"kind": "base"
}
]
},
{
"phrase_key": "in effect",
"phrase": "in effect",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_effect_1",
"meaning_zh": "實際上；生效",
"example_en": "The new rules are in effect.",
"example_zh": "新規定已經生效。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "effect"
}
],
"forms": [
{
"form_key": "in effect",
"kind": "base"
}
]
},
{
"phrase_key": "in favor of",
"phrase": "in favor of",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_favor_of_1",
"meaning_zh": "贊成",
"example_en": "Most students are in favor of the idea.",
"example_zh": "多數學生贊成這個想法。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "favor of"
}
],
"forms": [
{
"form_key": "in favor of",
"kind": "base"
}
]
},
{
"phrase_key": "in general",
"phrase": "in general",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_general_1",
"meaning_zh": "一般來說",
"example_en": "In general, I like this book.",
"example_zh": "一般來說我喜歡這本書。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "general"
}
],
"forms": [
{
"form_key": "in general",
"kind": "base"
}
]
},
{
"phrase_key": "in line",
"phrase": "in line",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_line_1",
"meaning_zh": "排隊",
"example_en": "We waited in line for an hour.",
"example_zh": "我們排了一小時的隊。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "line"
}
],
"forms": [
{
"form_key": "in line",
"kind": "base"
}
]
},
{
"phrase_key": "in need",
"phrase": "in need",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_need_1",
"meaning_zh": "有需要",
"example_en": "We collect food for families in need.",
"example_zh": "我們為有需要的家庭募集食物。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "need"
}
],
"forms": [
{
"form_key": "in need",
"kind": "base"
}
]
},
{
"phrase_key": "in particular",
"phrase": "in particular",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_particular_1",
"meaning_zh": "尤其",
"example_en": "I like fruit, mangoes in particular.",
"example_zh": "我喜歡水果，尤其是芒果。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "particular"
}
],
"forms": [
{
"form_key": "in particular",
"kind": "base"
}
]
},
{
"phrase_key": "in person",
"phrase": "in person",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_person_1",
"meaning_zh": "親自",
"example_en": "I want to thank her in person.",
"example_zh": "我想當面謝謝她。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "person"
}
],
"forms": [
{
"form_key": "in person",
"kind": "base"
}
]
},
{
"phrase_key": "in place of",
"phrase": "in place of",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_place_of_1",
"meaning_zh": "代替",
"example_en": "Use honey in place of sugar.",
"example_zh": "用蜂蜜代替糖。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "place of"
}
],
"forms": [
{
"form_key": "in place of",
"kind": "base"
}
]
},
{
"phrase_key": "in private",
"phrase": "in private",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_private_1",
"meaning_zh": "私下",
"example_en": "Can we talk in private?",
"example_zh": "我們可以私下談嗎？",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "private"
}
],
"forms": [
{
"form_key": "in private",
"kind": "base"
}
]
},
{
"phrase_key": "in public",
"phrase": "in public",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_public_1",
"meaning_zh": "公開",
"example_en": "He rarely speaks in public.",
"example_zh": "他很少公開發言。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "public"
}
],
"forms": [
{
"form_key": "in public",
"kind": "base"
}
]
},
{
"phrase_key": "in return",
"phrase": "in return",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_return_1",
"meaning_zh": "作為回報",
"example_en": "I helped him and he cooked for me in return.",
"example_zh": "我幫他，他煮飯給我當回報。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "return"
}
],
"forms": [
{
"form_key": "in return",
"kind": "base"
}
]
},
{
"phrase_key": "in short",
"phrase": "in short",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_short_1",
"meaning_zh": "簡言之",
"example_en": "In short, the plan failed.",
"example_zh": "簡言之，計畫失敗了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "short"
}
],
"forms": [
{
"form_key": "in short",
"kind": "base"
}
]
},
{
"phrase_key": "in sight",
"phrase": "in sight",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_sight_1",
"meaning_zh": "看得見",
"example_en": "There was no car in sight.",
"example_zh": "一台車都看不到。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "sight"
}
],
"forms": [
{
"form_key": "in sight",
"kind": "base"
}
]
},
{
"phrase_key": "in spite of",
"phrase": "in spite of",
"type": "prepositional_phrase",
"separable": false,
"level": 4,
"note_zh": null,
"sense_id": "in_spite_of_1",
"meaning_zh": "儘管",
"example_en": "We went out in spite of the rain.",
"example_zh": "儘管下雨我們還是出門了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "spite of"
}
],
"forms": [
{
"form_key": "in spite of",
"kind": "base"
}
]
},
{
"phrase_key": "in terms of",
"phrase": "in terms of",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_terms_of_1",
"meaning_zh": "就…而言",
"example_en": "In terms of price, this one is better.",
"example_zh": "就價格而言，這個比較好。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "terms of"
}
],
"forms": [
{
"form_key": "in terms of",
"kind": "base"
}
]
},
{
"phrase_key": "in the end",
"phrase": "in the end",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_the_end_1",
"meaning_zh": "最後",
"example_en": "In the end, everything was fine.",
"example_zh": "最後一切都沒事。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "the end"
}
],
"forms": [
{
"form_key": "in the end",
"kind": "base"
}
]
},
{
"phrase_key": "in time",
"phrase": "in time",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_time_1",
"meaning_zh": "及時",
"example_en": "The doctor was there just in time.",
"example_zh": "醫生剛好及時趕到。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "time"
}
],
"forms": [
{
"form_key": "in time",
"kind": "base"
}
]
},
{
"phrase_key": "in total",
"phrase": "in total",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_total_1",
"meaning_zh": "總共",
"example_en": "There are thirty students in total.",
"example_zh": "總共有三十位學生。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "total"
}
],
"forms": [
{
"form_key": "in total",
"kind": "base"
}
]
},
{
"phrase_key": "in trouble",
"phrase": "in trouble",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_trouble_1",
"meaning_zh": "有麻煩",
"example_en": "He is in trouble with his boss.",
"example_zh": "他惹上司不高興了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "trouble"
}
],
"forms": [
{
"form_key": "in trouble",
"kind": "base"
}
]
},
{
"phrase_key": "in turn",
"phrase": "in turn",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "in_turn_1",
"meaning_zh": "依次；轉而",
"example_en": "Each student spoke in turn.",
"example_zh": "學生依次發言。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "turn"
}
],
"forms": [
{
"form_key": "in turn",
"kind": "base"
}
]
},
{
"phrase_key": "in vain",
"phrase": "in vain",
"type": "prepositional_phrase",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "in_vain_1",
"meaning_zh": "徒勞",
"example_en": "They searched in vain.",
"example_zh": "他們白找了一場。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "vain"
}
],
"forms": [
{
"form_key": "in vain",
"kind": "base"
}
]
},
{
"phrase_key": "in view of",
"phrase": "in view of",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "in_view_of_1",
"meaning_zh": "鑑於",
"example_en": "In view of the weather, the game is off.",
"example_zh": "鑑於天氣狀況，比賽取消。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "in"
},
{
"seq": 2,
"role": "noun",
"text": "view of"
}
],
"forms": [
{
"form_key": "in view of",
"kind": "base"
}
]
},
{
"phrase_key": "next to",
"phrase": "next to",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "next_to_1",
"meaning_zh": "在…旁邊",
"example_en": "Sit next to me.",
"example_zh": "坐我旁邊。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "next"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "next to",
"kind": "base"
}
]
},
{
"phrase_key": "on average",
"phrase": "on average",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_average_1",
"meaning_zh": "平均",
"example_en": "I sleep seven hours on average.",
"example_zh": "我平均睡七小時。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "average"
}
],
"forms": [
{
"form_key": "on average",
"kind": "base"
}
]
},
{
"phrase_key": "on behalf of",
"phrase": "on behalf of",
"type": "prepositional_phrase",
"separable": false,
"level": 6,
"note_zh": null,
"sense_id": "on_behalf_of_1",
"meaning_zh": "代表",
"example_en": "I am writing on behalf of my class.",
"example_zh": "我代表全班寫這封信。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "behalf of"
}
],
"forms": [
{
"form_key": "on behalf of",
"kind": "base"
}
]
},
{
"phrase_key": "on board",
"phrase": "on board",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_board_1",
"meaning_zh": "在船（機）上",
"example_en": "All passengers are on board.",
"example_zh": "所有乘客都上機了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "board"
}
],
"forms": [
{
"form_key": "on board",
"kind": "base"
}
]
},
{
"phrase_key": "on business",
"phrase": "on business",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_business_1",
"meaning_zh": "出差",
"example_en": "He is in Tokyo on business.",
"example_zh": "他在東京出差。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "business"
}
],
"forms": [
{
"form_key": "on business",
"kind": "base"
}
]
},
{
"phrase_key": "on duty",
"phrase": "on duty",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_duty_1",
"meaning_zh": "值班",
"example_en": "Two nurses are on duty tonight.",
"example_zh": "今晚有兩位護理師值班。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "duty"
}
],
"forms": [
{
"form_key": "on duty",
"kind": "base"
}
]
},
{
"phrase_key": "on fire",
"phrase": "on fire",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_fire_1",
"meaning_zh": "著火",
"example_en": "The building is on fire.",
"example_zh": "那棟大樓著火了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "fire"
}
],
"forms": [
{
"form_key": "on fire",
"kind": "base"
}
]
},
{
"phrase_key": "on foot",
"phrase": "on foot",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_foot_1",
"meaning_zh": "步行",
"example_en": "We went there on foot.",
"example_zh": "我們走路去的。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "foot"
}
],
"forms": [
{
"form_key": "on foot",
"kind": "base"
}
]
},
{
"phrase_key": "on purpose",
"phrase": "on purpose",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_purpose_1",
"meaning_zh": "故意",
"example_en": "I didn't break it on purpose.",
"example_zh": "我不是故意弄壞的。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "purpose"
}
],
"forms": [
{
"form_key": "on purpose",
"kind": "base"
}
]
},
{
"phrase_key": "on sale",
"phrase": "on sale",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_sale_1",
"meaning_zh": "特價",
"example_en": "These shoes are on sale.",
"example_zh": "這雙鞋在特價。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "sale"
}
],
"forms": [
{
"form_key": "on sale",
"kind": "base"
}
]
},
{
"phrase_key": "on schedule",
"phrase": "on schedule",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_schedule_1",
"meaning_zh": "按時程",
"example_en": "The work is on schedule.",
"example_zh": "工作按時程進行。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "schedule"
}
],
"forms": [
{
"form_key": "on schedule",
"kind": "base"
}
]
},
{
"phrase_key": "on the contrary",
"phrase": "on the contrary",
"type": "prepositional_phrase",
"separable": false,
"level": 5,
"note_zh": null,
"sense_id": "on_the_contrary_1",
"meaning_zh": "相反地",
"example_en": "It wasn't boring; on the contrary, I loved it.",
"example_zh": "一點都不無聊，相反地我很愛。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "the contrary"
}
],
"forms": [
{
"form_key": "on the contrary",
"kind": "base"
}
]
},
{
"phrase_key": "on the whole",
"phrase": "on the whole",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "on_the_whole_1",
"meaning_zh": "整體而言",
"example_en": "On the whole, it was a good year.",
"example_zh": "整體而言這一年不錯。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "the whole"
}
],
"forms": [
{
"form_key": "on the whole",
"kind": "base"
}
]
},
{
"phrase_key": "on time",
"phrase": "on time",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_time_1",
"meaning_zh": "準時",
"example_en": "The train arrived on time.",
"example_zh": "火車準時到站。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "time"
}
],
"forms": [
{
"form_key": "on time",
"kind": "base"
}
]
},
{
"phrase_key": "on top of",
"phrase": "on top of",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_top_of_1",
"meaning_zh": "在…上面；除了",
"example_en": "The cat is on top of the fridge.",
"example_zh": "貓在冰箱上面。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "on"
},
{
"seq": 2,
"role": "noun",
"text": "top of"
}
],
"forms": [
{
"form_key": "on top of",
"kind": "base"
}
]
},
{
"phrase_key": "out of date",
"phrase": "out of date",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "out_of_date_1",
"meaning_zh": "過時",
"example_en": "This map is out of date.",
"example_zh": "這張地圖過時了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "out"
},
{
"seq": 2,
"role": "noun",
"text": "of date"
}
],
"forms": [
{
"form_key": "out of date",
"kind": "base"
}
]
},
{
"phrase_key": "out of order",
"phrase": "out of order",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "out_of_order_1",
"meaning_zh": "故障",
"example_en": "The elevator is out of order.",
"example_zh": "電梯故障了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "out"
},
{
"seq": 2,
"role": "noun",
"text": "of order"
}
],
"forms": [
{
"form_key": "out of order",
"kind": "base"
}
]
},
{
"phrase_key": "out of place",
"phrase": "out of place",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "out_of_place_1",
"meaning_zh": "格格不入",
"example_en": "I felt out of place at the party.",
"example_zh": "我在那場派對上覺得格格不入。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "out"
},
{
"seq": 2,
"role": "noun",
"text": "of place"
}
],
"forms": [
{
"form_key": "out of place",
"kind": "base"
}
]
},
{
"phrase_key": "out of reach",
"phrase": "out of reach",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "out_of_reach_1",
"meaning_zh": "搆不到",
"example_en": "Keep medicine out of reach of children.",
"example_zh": "藥品請放在小孩搆不到的地方。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "out"
},
{
"seq": 2,
"role": "noun",
"text": "of reach"
}
],
"forms": [
{
"form_key": "out of reach",
"kind": "base"
}
]
},
{
"phrase_key": "out of work",
"phrase": "out of work",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "out_of_work_1",
"meaning_zh": "失業",
"example_en": "He has been out of work since May.",
"example_zh": "他從五月起就失業了。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "out"
},
{
"seq": 2,
"role": "noun",
"text": "of work"
}
],
"forms": [
{
"form_key": "out of work",
"kind": "base"
}
]
},
{
"phrase_key": "owing to",
"phrase": "owing to",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "owing_to_1",
"meaning_zh": "由於",
"example_en": "The match was canceled owing to snow.",
"example_zh": "比賽因雪取消。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "owing"
},
{
"seq": 2,
"role": "preposition",
"text": "to"
}
],
"forms": [
{
"form_key": "owing to",
"kind": "base"
}
]
},
{
"phrase_key": "under control",
"phrase": "under control",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "under_control_1",
"meaning_zh": "在控制中",
"example_en": "The fire is under control.",
"example_zh": "火勢已受控制。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "under"
},
{
"seq": 2,
"role": "noun",
"text": "control"
}
],
"forms": [
{
"form_key": "under control",
"kind": "base"
}
]
},
{
"phrase_key": "under pressure",
"phrase": "under pressure",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "under_pressure_1",
"meaning_zh": "在壓力下",
"example_en": "She works well under pressure.",
"example_zh": "她在壓力下表現很好。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "under"
},
{
"seq": 2,
"role": "noun",
"text": "pressure"
}
],
"forms": [
{
"form_key": "under pressure",
"kind": "base"
}
]
},
{
"phrase_key": "under way",
"phrase": "under way",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "under_way_1",
"meaning_zh": "進行中",
"example_en": "Repairs are under way.",
"example_zh": "維修正在進行中。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "under"
},
{
"seq": 2,
"role": "noun",
"text": "way"
}
],
"forms": [
{
"form_key": "under way",
"kind": "base"
}
]
},
{
"phrase_key": "up to date",
"phrase": "up to date",
"type": "prepositional_phrase",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "up_to_date_1",
"meaning_zh": "最新的",
"example_en": "Keep your contact information up to date.",
"example_zh": "請讓聯絡資料保持最新。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "up"
},
{
"seq": 2,
"role": "noun",
"text": "to date"
}
],
"forms": [
{
"form_key": "up to date",
"kind": "base"
}
]
},
{
"phrase_key": "with regard to",
"phrase": "with regard to",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "with_regard_to_1",
"meaning_zh": "關於",
"example_en": "I have a question with regard to the test.",
"example_zh": "關於這次考試我有個問題。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "with"
},
{
"seq": 2,
"role": "noun",
"text": "regard to"
}
],
"forms": [
{
"form_key": "with regard to",
"kind": "base"
}
]
},
{
"phrase_key": "without doubt",
"phrase": "without doubt",
"type": "prepositional_phrase",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "without_doubt_1",
"meaning_zh": "無疑",
"example_en": "She is without doubt the best player.",
"example_zh": "她無疑是最好的球員。",
"components": [
{
"seq": 1,
"role": "preposition",
"text": "without"
},
{
"seq": 2,
"role": "noun",
"text": "doubt"
}
],
"forms": [
{
"form_key": "without doubt",
"kind": "base"
}
]
},
{
"phrase_key": "all of a sudden",
"phrase": "all of a sudden",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "all_of_a_sudden_1",
"meaning_zh": "突然間",
"example_en": "All of a sudden, the lights went out.",
"example_zh": "突然間燈全熄了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "all"
},
{
"seq": 2,
"role": "adverb",
"text": "of"
},
{
"seq": 3,
"role": "adverb",
"text": "a"
},
{
"seq": 4,
"role": "adverb",
"text": "sudden"
}
],
"forms": [
{
"form_key": "all of a sudden",
"kind": "base"
}
]
},
{
"phrase_key": "as far as",
"phrase": "as far as",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_far_as_1",
"meaning_zh": "就…而言；遠至",
"example_en": "As far as I know, he is at home.",
"example_zh": "就我所知，他在家。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "adverb",
"text": "far"
},
{
"seq": 3,
"role": "conjunction",
"text": "as"
}
],
"forms": [
{
"form_key": "as far as",
"kind": "base"
}
]
},
{
"phrase_key": "as if",
"phrase": "as if",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_if_1",
"meaning_zh": "彷彿",
"example_en": "He talks as if he knows everything.",
"example_zh": "他講得好像什麼都知道。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "conjunction",
"text": "if"
}
],
"forms": [
{
"form_key": "as if",
"kind": "base"
}
]
},
{
"phrase_key": "as long as",
"phrase": "as long as",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_long_as_1",
"meaning_zh": "只要",
"example_en": "You can stay as long as you are quiet.",
"example_zh": "只要你安靜就可以留下來。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "adverb",
"text": "long"
},
{
"seq": 3,
"role": "conjunction",
"text": "as"
}
],
"forms": [
{
"form_key": "as long as",
"kind": "base"
}
]
},
{
"phrase_key": "as though",
"phrase": "as though",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_though_1",
"meaning_zh": "彷彿",
"example_en": "It looks as though it will rain.",
"example_zh": "看起來像是要下雨了。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "conjunction",
"text": "though"
}
],
"forms": [
{
"form_key": "as though",
"kind": "base"
}
]
},
{
"phrase_key": "as usual",
"phrase": "as usual",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "as_usual_1",
"meaning_zh": "一如往常",
"example_en": "He was late as usual.",
"example_zh": "他一如往常地遲到。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "adverb",
"text": "usual"
}
],
"forms": [
{
"form_key": "as usual",
"kind": "base"
}
]
},
{
"phrase_key": "as well",
"phrase": "as well",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_well_1",
"meaning_zh": "也",
"example_en": "I want to come as well.",
"example_zh": "我也想來。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "adverb",
"text": "well"
}
],
"forms": [
{
"form_key": "as well",
"kind": "base"
}
]
},
{
"phrase_key": "as well as",
"phrase": "as well as",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "as_well_as_1",
"meaning_zh": "以及",
"example_en": "She speaks French as well as English.",
"example_zh": "她會說英文以及法文。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "as"
},
{
"seq": 2,
"role": "adverb",
"text": "well"
},
{
"seq": 3,
"role": "conjunction",
"text": "as"
}
],
"forms": [
{
"form_key": "as well as",
"kind": "base"
}
]
},
{
"phrase_key": "back and forth",
"phrase": "back and forth",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "back_and_forth_1",
"meaning_zh": "來回",
"example_en": "He walked back and forth in the hall.",
"example_zh": "他在走廊來回踱步。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "back"
},
{
"seq": 2,
"role": "adverb",
"text": "and"
},
{
"seq": 3,
"role": "adverb",
"text": "forth"
}
],
"forms": [
{
"form_key": "back and forth",
"kind": "base"
}
]
},
{
"phrase_key": "day after day",
"phrase": "day after day",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "day_after_day_1",
"meaning_zh": "日復一日",
"example_en": "It rained day after day.",
"example_zh": "雨日復一日地下。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "day"
},
{
"seq": 2,
"role": "adverb",
"text": "after"
},
{
"seq": 3,
"role": "adverb",
"text": "day"
}
],
"forms": [
{
"form_key": "day after day",
"kind": "base"
}
]
},
{
"phrase_key": "each other",
"phrase": "each other",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "each_other_1",
"meaning_zh": "彼此",
"example_en": "They help each other.",
"example_zh": "他們互相幫忙。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "each"
},
{
"seq": 2,
"role": "adverb",
"text": "other"
}
],
"forms": [
{
"form_key": "each other",
"kind": "base"
}
]
},
{
"phrase_key": "even if",
"phrase": "even if",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "even_if_1",
"meaning_zh": "即使",
"example_en": "I will go even if it rains.",
"example_zh": "就算下雨我也會去。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "even"
},
{
"seq": 2,
"role": "conjunction",
"text": "if"
}
],
"forms": [
{
"form_key": "even if",
"kind": "base"
}
]
},
{
"phrase_key": "even though",
"phrase": "even though",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "even_though_1",
"meaning_zh": "儘管",
"example_en": "Even though he was tired, he kept working.",
"example_zh": "儘管很累，他還是繼續工作。",
"components": [
{
"seq": 1,
"role": "conjunction",
"text": "even"
},
{
"seq": 2,
"role": "conjunction",
"text": "though"
}
],
"forms": [
{
"form_key": "even though",
"kind": "base"
}
]
},
{
"phrase_key": "every now and then",
"phrase": "every now and then",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "every_now_and_then_1",
"meaning_zh": "偶爾",
"example_en": "I call her every now and then.",
"example_zh": "我偶爾會打給她。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "every"
},
{
"seq": 2,
"role": "adverb",
"text": "now"
},
{
"seq": 3,
"role": "adverb",
"text": "and"
},
{
"seq": 4,
"role": "adverb",
"text": "then"
}
],
"forms": [
{
"form_key": "every now and then",
"kind": "base"
}
]
},
{
"phrase_key": "for the time being",
"phrase": "for the time being",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "for_the_time_being_1",
"meaning_zh": "暫時",
"example_en": "You can use my desk for the time being.",
"example_zh": "你可以暫時用我的書桌。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "for"
},
{
"seq": 2,
"role": "adverb",
"text": "the"
},
{
"seq": 3,
"role": "adverb",
"text": "time"
},
{
"seq": 4,
"role": "adverb",
"text": "being"
}
],
"forms": [
{
"form_key": "for the time being",
"kind": "base"
}
]
},
{
"phrase_key": "had better",
"phrase": "had better",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": "後面接原形動詞",
"sense_id": "had_better_1",
"meaning_zh": "最好",
"example_en": "You had better see a doctor.",
"example_zh": "你最好去看醫生。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "had"
},
{
"seq": 2,
"role": "adverb",
"text": "better"
}
],
"forms": [
{
"form_key": "had better",
"kind": "base"
}
]
},
{
"phrase_key": "little by little",
"phrase": "little by little",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "little_by_little_1",
"meaning_zh": "一點一點",
"example_en": "Little by little, her English improved.",
"example_zh": "她的英文一點一點進步了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "little"
},
{
"seq": 2,
"role": "adverb",
"text": "by"
},
{
"seq": 3,
"role": "adverb",
"text": "little"
}
],
"forms": [
{
"form_key": "little by little",
"kind": "base"
}
]
},
{
"phrase_key": "more or less",
"phrase": "more or less",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "more_or_less_1",
"meaning_zh": "或多或少",
"example_en": "The job is more or less done.",
"example_zh": "工作大致上做完了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "more"
},
{
"seq": 2,
"role": "adverb",
"text": "or"
},
{
"seq": 3,
"role": "adverb",
"text": "less"
}
],
"forms": [
{
"form_key": "more or less",
"kind": "base"
}
]
},
{
"phrase_key": "no longer",
"phrase": "no longer",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "no_longer_1",
"meaning_zh": "不再",
"example_en": "He no longer lives here.",
"example_zh": "他不住這裡了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "no"
},
{
"seq": 2,
"role": "adverb",
"text": "longer"
}
],
"forms": [
{
"form_key": "no longer",
"kind": "base"
}
]
},
{
"phrase_key": "no matter",
"phrase": "no matter",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "no_matter_1",
"meaning_zh": "無論",
"example_en": "No matter what happens, call me.",
"example_zh": "不管發生什麼事都打給我。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "no"
},
{
"seq": 2,
"role": "adverb",
"text": "matter"
}
],
"forms": [
{
"form_key": "no matter",
"kind": "base"
}
]
},
{
"phrase_key": "no wonder",
"phrase": "no wonder",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "no_wonder_1",
"meaning_zh": "難怪",
"example_en": "No wonder you are hungry.",
"example_zh": "難怪你會餓。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "no"
},
{
"seq": 2,
"role": "adverb",
"text": "wonder"
}
],
"forms": [
{
"form_key": "no wonder",
"kind": "base"
}
]
},
{
"phrase_key": "now that",
"phrase": "now that",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "now_that_1",
"meaning_zh": "既然",
"example_en": "Now that you are here, we can start.",
"example_zh": "既然你來了，我們可以開始了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "now"
},
{
"seq": 2,
"role": "conjunction",
"text": "that"
}
],
"forms": [
{
"form_key": "now that",
"kind": "base"
}
]
},
{
"phrase_key": "on and off",
"phrase": "on and off",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "on_and_off_1",
"meaning_zh": "斷斷續續",
"example_en": "It has rained on and off all day.",
"example_zh": "雨整天斷斷續續地下。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "on"
},
{
"seq": 2,
"role": "adverb",
"text": "and"
},
{
"seq": 3,
"role": "adverb",
"text": "off"
}
],
"forms": [
{
"form_key": "on and off",
"kind": "base"
}
]
},
{
"phrase_key": "once in a while",
"phrase": "once in a while",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "once_in_a_while_1",
"meaning_zh": "偶爾",
"example_en": "We eat pizza once in a while.",
"example_zh": "我們偶爾吃披薩。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "once"
},
{
"seq": 2,
"role": "adverb",
"text": "in"
},
{
"seq": 3,
"role": "adverb",
"text": "a"
},
{
"seq": 4,
"role": "adverb",
"text": "while"
}
],
"forms": [
{
"form_key": "once in a while",
"kind": "base"
}
]
},
{
"phrase_key": "one another",
"phrase": "one another",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "one_another_1",
"meaning_zh": "互相",
"example_en": "The players trust one another.",
"example_zh": "球員們互相信任。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "one"
},
{
"seq": 2,
"role": "adverb",
"text": "another"
}
],
"forms": [
{
"form_key": "one another",
"kind": "base"
}
]
},
{
"phrase_key": "one by one",
"phrase": "one by one",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "one_by_one_1",
"meaning_zh": "一個接一個",
"example_en": "The guests left one by one.",
"example_zh": "客人一個接一個離開了。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "one"
},
{
"seq": 2,
"role": "adverb",
"text": "by"
},
{
"seq": 3,
"role": "adverb",
"text": "one"
}
],
"forms": [
{
"form_key": "one by one",
"kind": "base"
}
]
},
{
"phrase_key": "other than",
"phrase": "other than",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "other_than_1",
"meaning_zh": "除了",
"example_en": "No one knows other than me.",
"example_zh": "除了我沒有人知道。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "other"
},
{
"seq": 2,
"role": "conjunction",
"text": "than"
}
],
"forms": [
{
"form_key": "other than",
"kind": "base"
}
]
},
{
"phrase_key": "over and over",
"phrase": "over and over",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "over_and_over_1",
"meaning_zh": "一再",
"example_en": "I read the letter over and over.",
"example_zh": "那封信我讀了一遍又一遍。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "over"
},
{
"seq": 2,
"role": "adverb",
"text": "and"
},
{
"seq": 3,
"role": "adverb",
"text": "over"
}
],
"forms": [
{
"form_key": "over and over",
"kind": "base"
}
]
},
{
"phrase_key": "rather than",
"phrase": "rather than",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "rather_than_1",
"meaning_zh": "而不是",
"example_en": "I would walk rather than drive.",
"example_zh": "我寧願走路而不是開車。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "rather"
},
{
"seq": 2,
"role": "conjunction",
"text": "than"
}
],
"forms": [
{
"form_key": "rather than",
"kind": "base"
}
]
},
{
"phrase_key": "so far",
"phrase": "so far",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "so_far_1",
"meaning_zh": "到目前為止",
"example_en": "So far, everything is fine.",
"example_zh": "到目前為止一切都好。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "so"
},
{
"seq": 2,
"role": "adverb",
"text": "far"
}
],
"forms": [
{
"form_key": "so far",
"kind": "base"
}
]
},
{
"phrase_key": "sooner or later",
"phrase": "sooner or later",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "sooner_or_later_1",
"meaning_zh": "遲早",
"example_en": "Sooner or later, he will find out.",
"example_zh": "他遲早會發現。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "sooner"
},
{
"seq": 2,
"role": "adverb",
"text": "or"
},
{
"seq": 3,
"role": "adverb",
"text": "later"
}
],
"forms": [
{
"form_key": "sooner or later",
"kind": "base"
}
]
},
{
"phrase_key": "step by step",
"phrase": "step by step",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "step_by_step_1",
"meaning_zh": "逐步",
"example_en": "Follow the recipe step by step.",
"example_zh": "照著食譜一步一步來。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "step"
},
{
"seq": 2,
"role": "adverb",
"text": "by"
},
{
"seq": 3,
"role": "adverb",
"text": "step"
}
],
"forms": [
{
"form_key": "step by step",
"kind": "base"
}
]
},
{
"phrase_key": "such as",
"phrase": "such as",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": null,
"sense_id": "such_as_1",
"meaning_zh": "例如",
"example_en": "I like sports such as tennis.",
"example_zh": "我喜歡像網球這類的運動。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "such"
},
{
"seq": 2,
"role": "conjunction",
"text": "as"
}
],
"forms": [
{
"form_key": "such as",
"kind": "base"
}
]
},
{
"phrase_key": "up and down",
"phrase": "up and down",
"type": "fixed_expression",
"separable": false,
"level": 2,
"note_zh": null,
"sense_id": "up_and_down_1",
"meaning_zh": "上下；起伏",
"example_en": "The kids jumped up and down.",
"example_zh": "孩子們跳上跳下。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "up"
},
{
"seq": 2,
"role": "adverb",
"text": "and"
},
{
"seq": 3,
"role": "adverb",
"text": "down"
}
],
"forms": [
{
"form_key": "up and down",
"kind": "base"
}
]
},
{
"phrase_key": "used to",
"phrase": "used to",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": "後面接原形動詞；跟 be used to（習慣於）不一樣",
"sense_id": "used_to_1",
"meaning_zh": "以前常常",
"example_en": "I used to live in Tainan.",
"example_zh": "我以前住在台南。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "used"
},
{
"seq": 2,
"role": "adverb",
"text": "to"
}
],
"forms": [
{
"form_key": "used to",
"kind": "base"
}
]
},
{
"phrase_key": "would rather",
"phrase": "would rather",
"type": "fixed_expression",
"separable": false,
"level": 3,
"note_zh": "後面接原形動詞",
"sense_id": "would_rather_1",
"meaning_zh": "寧願",
"example_en": "I would rather stay home.",
"example_zh": "我寧願待在家。",
"components": [
{
"seq": 1,
"role": "adverb",
"text": "would"
},
{
"seq": 2,
"role": "adverb",
"text": "rather"
}
],
"forms": [
{
"form_key": "would rather",
"kind": "base"
}
]
}
]
$payload$::jsonb) as r(phrase_key text, phrase text, type text, separable boolean, level int, note_zh text,
  sense_id text, meaning_zh text, example_en text, example_zh text, components jsonb, forms jsonb)
where not exists (select 1 from public.juango_phrases p where p.phrase_key = r.phrase_key);

insert into public.juango_phrases (phrase_key, phrase, type, separable, level, note_zh, source, verified)
select phrase_key, phrase, type, separable, level, note_zh, 'ai', false from _new_phrases;

insert into public.juango_senses (sense_id, entry_type, entry_key, meaning_zh, example_en, example_zh, source, verified)
select sense_id, 'phrase', phrase_key, meaning_zh, example_en, example_zh, 'ai', false from _new_phrases
on conflict (sense_id) do nothing;

insert into public.juango_phrase_components (phrase_key, seq, text, role)
select n.phrase_key, c.seq, c.text, c.role
from _new_phrases n, jsonb_to_recordset(n.components) as c(seq int, text text, role text);

insert into public.juango_phrase_forms (form_key, phrase_key, kind)
select f.form_key, n.phrase_key, f.kind
from _new_phrases n, jsonb_to_recordset(n.forms) as f(form_key text, kind text);

commit;
