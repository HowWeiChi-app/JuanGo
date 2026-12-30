"""規則 v2：以「類型」判斷是不是該背的片語（一個類型只有一個答案，所有句子都一致）。
judge(類型) → "y" 是片語、"n" 不是、"?" 拿不準（訓練時不計分，不當反例）。
和 v1 的差別：納入 動詞／形容詞／名詞＋to 不定詞、名詞＋介系詞、數量詞＋of、固定的被動 by。
依據：使用者親手標的題目（began to、agreed to、is said to、dedication to、returned to、waiting for 都是 Y）。
仍然不標：動詞＋受詞＋to（advise women to）、自由的動詞＋受詞、單純時間地點、名詞＋of（數量詞除外）。"""
def S(t): return {x.strip() for x in t.replace("\n", ",").split(",") if x.strip()}
def X(t):
    """'to: go return' → {'go to','return to'}"""
    out = set()
    for line in t.strip().split("\n"):
        p, ws = line.split(":", 1); out |= {f"{w.replace('_', ' ')} {p.strip()}" for w in ws.split()}
    return out

# 動詞＋介系詞（原形）
V_Y = X("""
to: go return lead come respond move listen speak travel belong point matter rise fall agree contribute cling refer head turn talk spread appeal rush lie apologize report amount lose happen relate adapt apply switch connect stick subscribe add bring confess commit object react retreat submit revert commute donate reply progress surrender adhere pertain stoop cater conform correspond yield resort attend consent admit link write lean attach amount_up devote dedicate see tend get stretch bow count listen_carefully contribute look
for: wait look search pay ask call work prepare leave apologize cheer hope apply account care fight compete qualify vote push study allow plead fear vie reach opt stand fall beg make aim bid long gasp shout run head go provide substitute stay listen hunt compensate search settle yearn strive arrange charge blame mistake exchange save thank root campaign mourn volunteer audition
with: come deal work meet struggle share speak come begin finish live start agree communicate go help cope coincide play interfere end chat disagree interact cooperate collaborate collide comply flirt continue assist sign respond teem partner talk sway experiment stay discriminate associate argue compete compare consult identify sympathize tamper mix combine part put_up burst overflow tremble shake scream do merge sleep bargain negotiate connect communicate reason
from: come rise range suffer return recover graduate benefit move fall drift resign choose run withdraw die emerge differ hail stem retire depart vanish hear steal deviate refrain result escape flow drop disappear arise derive learn hide separate distinguish originate borrow prevent expect graduate abstain break transform vary shift
of: consist die dream speak complain think disapprove warn beware hear approve boast conceive dispose smell get_rid take_care repent know
into: move go turn burst break get fall walk run rush sink grow crash head vanish drive expand look transform develop divide translate slip dive crumble fade escalate fit blend pour bump merge erupt plunge jump enter descend change step sail flow evolve enter pull tap delve tear bite
at: arrive look stare smile laugh shout wave gaze point marvel hint shoot excel aim glance yell work peck bark peer wonder grin frown snap throw poke
as: serve act work see operate describe emerge identify regard pose function double dress begin start know
like: look feel seem sound act taste smell
about: talk complain learn ask worry care think argue speak know say hear lie boast concern brag write forget dream feel wonder inquire read joke
on: rely depend focus work insist live rest call agree vote concentrate decide spend comment settle feed reflect lean cheat spy embark base impose build plan bet count draw hang_on congratulate report touch dwell elaborate knock tread act step pounce intrude expand rule press weigh prey operate remark center frown
in: result participate engage invest specialize involve believe succeed live indulge arrive dissolve bask major intervene culminate persist confide join interest trust enroll differ absorb excel lie dress immerse check fail assist cooperate consist deal
by: abide stand pass drop come stop go get swear drive live
through: go get come live pass look flip sweep break slip run sort push walk rush fall skim pull see leaf browse suffer flow
over: argue take run fight preside hand turn think stumble get fall go watch win knock talk hang come look trip lean start
across: come run spread stumble get
against: protest guard discriminate fight compete lean argue warn vote rebel protect struggle defend
after: look take name ask run inquire chase go
around: turn get gather revolve look go come hang move center walk run show wander travel stick
up: *
out: *
off: *
down: *
away: *
back: *
aside: *
apart: *
together: *
ahead: *
forward: *
without: do go
upon: rely depend call come look based build act
along: get go come bring sing
toward: work head move
towards: work head move
""".replace(" *", ""))
V_N = S("say in,say of,say at,say with,say after,say on,say about,see by,come at,come after,come under,walk down,roll down,rush down,slide down,continue up,run to,walk to,make by,walk to")
V_M = S("walk to,rush to,drift from,sail into,drive to,gather around,gather on,wait in,wait on,walk past,run toward,sit back,wave to,cruise to,crash against,climb onto,step onto,work under,play for,play against,run against,run for,travel with,close for,close in,last for,sit at,score for,walk from,hide in,hide from,hang from,hang over,rise above,rise over,crack under,hide behind,push toward,stand before,stand beside,feel about,hope to,walk across,drift through,drift across,walk through,sail through,travel through,wander through,work through,wind through,echo through,spread through,sweep across,sweep through,start on,start in,begin in,begin at,live near,struggle for,rise to,rise from,participate as,play in,stay in,remain in,sit in,sit on,stand in,stand on,sleep on,sleep in,settle in,fight in,vote in,train in,compete in,swim in,serve in,serve on,end in,land on,land in,appear on,appear in,occur in,publish in,locate in,locate on,store in,thrive in,survive in,trap in,catch in,lock in,hang in,hang on,hold in,keep in,leave in,leave on,place in,place on,put in,put on,wrap in,include in,find in,use in,make in,happen in,happen on,write in,write on,meet in,meet on,fall in,fall on,gather in,work in,stop at,stop in,start at,return with,return for,meet at,meet for,recover after,study at,play at,live under,run in,run on,walk in,walk on,vanish from,stop by,speak in,speak on,write from,arrive for,leave at,leave with,open at,open to,open with,open in,open on,lead by,step on,play on,put into,take to,take for,take in,take on,go after,do for")
V_M = {x for x in V_M if not (x.split()[0] in S("sit,stand,wait,sleep,stay,remain,appear,land,occur,store,hide,hang,place,find,use,make,happen,write,meet,gather,locate,publish,leave,hold,keep,lock,catch,start,begin,open,close,play,run,swim,serve,train,vote,survive,thrive,study,speak,work,step,fight,compete,score,arrive,return,recover,travel,settle,wrap,include,put,fall,walk") and x.split()[-1] in S("in,on,at,under,after,near,outside,beside,before,with"))}   # 地點、時間用法明確當反例
PRT = S("up,out,off,down,away,back,aside,apart,together,ahead,forward")
# 被動／過去分詞＋介系詞
PAS_Y = S("""suspended for,engaged to,sworn in,gripped by,supplied to,charged with,filled with,accused of,known for,made of,faced with,covered with,covered in,known as,aimed at,exposed to,regarded as,related to,exhausted from,identified as,lined with,made from,sentenced to,decorated with,described as,seen as,crowded with,linked to,attributed to,compared to,reduced to,committed to,referred to,banned from,deprived of,associated with,tied to,used to,used for,equipped with,compared with,attached to,limited to,suspected of,diagnosed with,stripped of,composed of,assigned to,dedicated to,obsessed with,located at,located in,located on,mixed with,converted into,convicted of,linked with,credited with,tampered with,replaced with,turned into,divided into,known to,confined to,rid of,loaded with,topped with,inundated with,viewed as,treated as,intended for,recognized as,blessed with,disguised as,adorned with,infected with,restricted to,affiliated with,based on,focused on,involved in,interested in,engaged in,dressed in,connected to,connected with,married to,devoted to,addicted to,attracted to,opposed to,accustomed to,satisfied with,pleased with,disappointed with,disappointed in,disappointed by,bored with,concerned about,concerned with,worried about,excited about,tired of,scared of,frightened of,ashamed of,packed with,surrounded by,surrounded with,followed by,accompanied by,caused by,affected by,influenced by,inspired by,impressed by,impressed with,amazed by,amazed at,surprised by,surprised at,shocked by,shocked at,fascinated by,moved by,touched by,struck by,overwhelmed by,haunted by,puzzled by,startled by,stunned by,captivated by,delighted by,delighted with,frustrated by,driven by,replaced by,powered by,characterized by,threatened by,soaked in,wrapped in,embedded in,trapped in,stuck in,lost in,buried in,injured in,rooted in,skilled in,experienced in,situated in,prepared for,qualified for,praised for,criticized for,blamed for,admired for,prized for,nominated for,renowned for,noted for,punished for,arrested for,responsible for,trusted with,protected from,excluded from,freed from,derived from,separated from,isolated from,exempted from,discharged from,adapted to,entitled to,subjected to,similar to,honored with,armed with,provided with,familiar with,fed up with,gone to,taken from,taken to,built on,cut off from,remembered as,listed as,accepted as,left behind""")
# 動詞＋to 不定詞
VTO_Y = S("begin,decide,refuse,continue,seem,hope,choose,plan,fail,agree,manage,struggle,appear,promise,threaten,start,seek,aim,attempt,dare,tend,prefer,claim,decline,vow,prepare,offer,pledge,intend,afford,strive,aspire,hesitate,bother,expect,happen,learn,volunteer,serve,resolve,scramble,conspire,prove,use,opt,long,pretend,deserve,cease,proceed,undertake,venture,consent,demand,swear,yearn")
VTO_M = S("wish,help,vote,look,rush,fight,forget,remember,get,come,set,mean,determine")   # want／need／try／like／love／have to 太基本，明確當反例
PASTO_Y = S("expected,forced,designed,scheduled,set,begun,asked,believed,used,allowed,said,needed,required,meant,ordered,found,warned,advised,intended,supposed,invited,agreed,decided,authorized,known,told,slated,considered,planned,managed,failed,thought,relieved,poised,alleged,encouraged,inspired,bound,proved,destined,estimated,reported,obliged,compelled,permitted,inclined,determined,urged,tempted,prepared,entitled,qualified,refused,hoped,vowed,continued,threatened,offered,chosen,motivated,instructed,taught,obligated,assumed,rumored")
ATO_Y = S("unable,able,ready,willing,likely,eager,about,sure,due,unlikely,unwilling,eligible,determined,free,reluctant,keen,prepared,certain,quick,desperate,anxious,bound,apt,prone,liable,inclined,hesitant,afraid,proud,slow,set")
ATO_N = S("awesome,first,little,much,many,best,interesting,tough,enough")
NTO_Y = S("decision,plan,way,effort,chance,ability,attempt,opportunity,refusal,right,reason,promise,willingness,failure,desire,permission,pledge,inability,freedom,responsibility,urge,tendency,intention,need,proposal,request,bid,power,agreement,authority,obligation,capacity,potential,reluctance,determination,commitment,motivation,intent,incentive,pressure,threat")
NTO_N = S("place,day,month,one,lot,year,hour,minute,thing,money,bill,game,program,move,contract,evidence")
A_Y = X("""
as: such same
of: full tired capable guilty proud aware short critical free afraid worthy unaware clear skeptical suspicious wary fond ashamed certain sure jealous envious typical characteristic conscious independent scared convinced most many several first more enough few much glad ignorant tolerant hopeful ahead devoid reminiscent instead none each all
for: responsible ready essential famous good available eligible suitable grateful renowned necessary liable important eager desperate bad thankful sorry known perfect vital anxious difficult hard impossible safe useful late greedy homesick
to: due open close available essential resistant closer similar kind loyal accustomed susceptible invisible contrary married adjacent immune subject vulnerable visible relevant applicable conducive important unique identical next prior equal sensitive superior inferior harmful thanks polite cruel rude devoted allergic opposed grateful related used helpful beneficial familiar new faithful owing according comparable equivalent indifferent true obvious proportional central parallel
in: interested rich lacking successful fluent instrumental proficient confident deficient abundant absorbed skilled active involved
about: worried excited concerned curious uneasy careful serious enthusiastic nervous happy sure optimistic pessimistic anxious passionate crazy sad angry right wrong certain honest positive mad skeptical confident
with: familiar popular happy pregnant unhappy complete careful fraught satisfied angry busy heavy patient consistent comfortable compatible generous bored pleased content strict acquainted wrong
from: different free separate absent safe far apart exempt distinct absent tired
at: good better bad amazed adept surprised skilled excellent terrible angry brilliant expert quick
on: dependent keen reliant intent hard based
by: amazed
than: more less other rather
""")
A_N = S("latest on,more about,untouched by,dead in,careful not,clear that,quiet at,quiet in,intense that,strong that,surprised when,evident in,warm in,deep in,tired after,more in,calm during,many in,best in,available on,available at,available in,higher than,lower than,smaller than,bigger than,cold in,due on,silent in,silent for,alone in,better than,worse than,older than,unchanged for,final at,good on,wet after,nervous before,latest in,guilty in,first in,second in,common in,other in,open at,open until,cheaper than,lighter than,safe in,better in,good in,clear at,alive in,asleep in,popular in,awake until,cloudy with,free with")
# 名詞＋介系詞
N_Y = X("""
to: visitor trip access thank response damage exposure home addition approach commitment threat answer key right contribution devotion loyalty attitude dedication solution reaction resistance objection attention alternative introduction reference relation resemblance similarity sensitivity invitation contrast barrier guide attachment obstacle connection return tribute apology adaptation loss visit change witness exception preference route entrance reply
for: reason demand support request opportunity need reputation respect passion search preparation call plan love desire room responsibility consideration concern admiration affection sympathy talent hope basis cure reward praise preference remedy recipe thirst hunger care appreciation excuse punishment excitement award cause candidate time
on: effect impact attack ban restriction influence report focus emphasis pressure dependence advice comment lecture decision reliance information strain expert perspective tax burden limit book
in: change rise interest role increase drop delay growth place decline investment belief involvement difference confidence faith participation success experience crack difficulty pride trust reduction improvement advance shift skill part pleasure expert trouble gap
with: relationship contact interview connection deal partnership meeting problem interaction conversation communication experience trouble competition friendship agreement encounter date match conflict contract
about: question story concern information complaint rumor worry remark news idea doubt knowledge debate curiosity warning discussion truth fact belief
into: investigation insight research inquiry transformation entry look
over: control victory dispute debate concern advantage power argument influence conflict worry
between: link difference relationship connection balance gap conflict comparison distinction choice similarity gulf
from: pressure protection criticism escape help relief freedom distance difference absence support benefit warning
against: fight protection protest discrimination crime prejudice defense war struggle campaign evidence allegation
of: thousand hundred million billion dozen lot number plenty series couple pair variety handful half majority none rest range piece kind type sort bit amount ton array minority collection
toward: attitude
towards: attitude
""")
N_M = X("""
of: lack risk sign chance trace crowd bunch cup glass bottle slice pack
that: fact sign evidence hope possibility chance doubt
but: choice
for: game target funding way
to: way flight tour letter loss time
""")
# 動詞＋名詞（輕動詞、慣用搭配）
VN_Y = S("""take place,take part,take care,take advantage,take action,take time,take turn,take note,take pride,take notice,take control,take charge,take root,take effect,take step,take responsibility,take risk,take break,take breath,take aim,take pleasure,take measure,take precaution,take refuge,take revenge,take account,take office,take toll,take hold,take shape,take picture,take photo,take look,take test,take interest,take credit,take stock,take stand
make decision,make mistake,make sense,make sure,make effort,make progress,make difference,make fun,make use,make friend,make money,make living,make way,make choice,make plan,make contribution,make promise,make history,make impression,make room,make excuse,make deal,make offer,make debut,make speech,make headline,make profit,make attempt,make wish,make contact,make bed,make reservation,make complaint,make suggestion,make adjustment,make compromise,make sacrifice,make confession,make recovery,make preparation,make eye
have effect,have impact,have trouble,have difficulty,have fun,have access,have influence,have chance,have time,have right,have interest,have faith,have control,have idea,have doubt,have choice,have sense,have advantage,have regard,have tendency,have respect,have potential
play role,play part,play trick,play key,pay attention,pay visit,pay price,pay tribute,pay heed,pay respect,give birth,give rise,give way,give speech,give permission,give advice,give example,give hand,give chance,give try,give lift,give credit,give thought,give hope,give warning,lose weight,lose control,lose sight,lose touch,lose interest,lose temper,lose hope,lose face,lose way,lose balance,lose patience,lose job,lose life,lose track,lose heart,lose confidence,gain weight,gain access,gain experience,gain control,gain attention,gain popularity,gain confidence,gain momentum,keep pace,keep track,keep promise,keep secret,keep eye,keep watch,keep distance,keep balance,keep touch,keep mind,catch fire,catch cold,catch sight,catch attention,catch eye,catch breath,draw attention,draw conclusion,draw crowd,pose threat,pose risk,pose danger,pose challenge,pose problem,raise awareness,raise money,raise question,raise concern,raise fund,raise voice,raise doubt,do harm,do homework,do damage,do favor,do well,do laundry,do dish,do job,set example,set foot,set sail,set goal,set fire,set stage,set tone,set free,hold breath,hold talk,hold record,reach agreement,reach conclusion,reach goal,reach consensus,reach peak,reach compromise,come clean,come true,go viral,go wrong,go bad,go crazy,go bankrupt,go missing,go blank,go unnoticed,break law,break news,break heart,break promise,break ground,break ice,break silence,meet need,meet demand,meet requirement,meet deadline,meet standard,face challenge,face charge,face difficulty,commit crime,commit suicide,commit murder,cause damage,cause harm,cause trouble,bear fruit,bear witness,express concern,express gratitude,express opinion,express interest,express feeling,save time,save money,spend time,spend day,spend year,spend money,waste time,kill time,run risk,run business,seek help,seek shelter,seek refuge,seek advice,tell truth,tell lie,tell difference,call attention,earn living,fall asleep,fall ill,fall victim,fall prey,fall apart,feel free,stand trial,stand chance,stand guard,achieve goal,follow suit,follow instruction,change mind,shake hand,shake head,cross line,cast doubt,cast vote,cast light,shed light,shed tear,place emphasis,place order,put pressure,put emphasis,put end,put effort,leave impression,leave mark,leave trace,attract attention,exert influence,plead guilty,lend hand,get rid,get lost,get married,get ready,get hurt,get involved,get divorced,get sick,get stuck,get used,claim responsibility,claim victory,declare war,deliver speech,conduct research,conduct experiment,conduct survey,launch campaign,launch attack,stay awake,stay alive,stay tuned,stay calm,stay healthy,keep quiet,keep alive,keep fit,keep calm,remain silent,stand still,stay put,stand firm,hold true,hold accountable,run dry,run wild,ring true,bridge gap,fill gap,fulfill dream,provide insight,skip class,skip meal,ease pain,fight fire,strike balance,strike deal,suffer loss,serve purpose,tie knot,turn heel,wage war,weather storm,make list""")
VN_M = S("have time,spend year,spend day,spend time,do good")
VN_N = S("take shelter,take trip,need time,take supplement")
# 固定說法（原文比對；@=冠詞或所有格，~=可插一個形容詞）
IDIOM = """
quite a bit of,quite a bit,quite a lot of,quite a few,a little bit of,without the need for,without the need to,
for example,for instance,such as,as well as,as well,rather than,instead of,other than,as soon as,as long as,as far as,as if,as though,even though,even if,so that,so far,in order to,in order that,due to,because of,thanks to,according to,along with,apart from,aside from,except for,regardless of,ahead of,out of,up to,owing to,prior to,next to,close to,more than,less than,no more than,no less than,no longer,not only,but also,at least,at most,at last,at first,at once,at all,at all costs,at any rate,at any cost,at times,at large,at risk,at stake,at ease,at length,at present,at hand,at random,at odds with,at the expense of,at the mercy of,at the same time,at the end of the day,at the hands of,at the cost of,at the heart of,at the age of,at the time of,at the end of,at the beginning of,at the edge of,at the bottom of,at the top of,at a loss,at a time,at war,at work,at heart,at peace,at sea
in addition to,in addition,in fact,in general,in particular,in short,in brief,in total,in turn,in vain,in advance,in case,in case of,in terms of,in charge of,in spite of,in favor of,in search of,in need of,in need,in place of,in place,in front of,in response to,in relation to,in contrast to,in contrast,in comparison with,in comparison,in accordance with,in connection with,in exchange for,in return for,in return,in honor of,in memory of,in light of,in the light of,in view of,in the wake of,in the face of,in the midst of,in the middle of,in the process of,in the course of,in the long run,in the end,in the event of,in the first place,in the meantime,in the name of,in the hope of,in the hope that,in hopes of,in hopes that,in the absence of,in the presence of,in part,in person,in private,in public,in common,in common with,in demand,in danger,in danger of,in trouble,in touch with,in touch,in time,in detail,in detail,in control of,in control,in use,in progress,in practice,in theory,in theory,in reality,in other words,in many ways,in a way,in a sense,in a row,in a hurry,in a rush,in preparation for,in support of,in pursuit of,in possession of,in partnership with,in lieu of,in line with,in line,in keeping with,in the way,in this way,in no way,in no time,in all,in any case,in effect,in depth,in doubt,in debt,in love with,in love,in ruins,in shape,in silence,in sight,in stock,in tears,in full,in half,in harmony with,in harmony,in history,in bulk,in good shape,in jeopardy,in half,in essence,in secret,in surprise,in shock,in fear,in pain,in charge
on behalf of,on the other hand,on the one hand,on the contrary,on the verge of,on the brink of,on the edge of,on the eve of,on the basis of,on the spot,on the way,on the way to,on the move,on the rise,on the run,on the whole,on the go,on time,on purpose,on average,on board,on duty,on sale,on display,on foot,on fire,on hold,on track,on trial,on strike,on schedule,on condition that,on condition of,on suspicion of,on account of,on top of,on @ own,on alert,on earth,on occasion,on the ground,on the heels of,on the lookout for,on the lookout,on the market,on the line,on a regular basis,on a daily basis,on a budget,on @ mind,on the outskirts of,on the sidelines,on second thought,on edge,on guard,on record,on impulse,on leave,on the house,on both sides of
by accident,by chance,by mistake,by hand,by far,by heart,by nature,by no means,by all means,by means of,by way of,by the way,by the time,by surprise,by contrast,by and large,by @ side,by law,by default,by force,by coincidence,by turns,by oneself,by himself,by herself,by themselves,by itself,by myself,by yourself,day by day,step by step,side by side,one by one,little by little,bit by bit,face to face,hand in hand,back and forth,up and down,over and over,again and again,time and again,now and then,every now and then,once in a while,once upon a time,once again,once more,all at once,all of a sudden,all the time,all the same,all the way,all day long,all along,all in all,all over,above all,after all,first of all,most of all,of course,of @ own,from time to time,from now on,from then on,from scratch,from afar,from start to finish,from beginning to end,for good,for free,for sure,for certain,for fun,for sale,for nothing,for granted,for once,for the sake of,for the time being,for the most part,for the first time,for fear of,for fear that,for the rest of,for the benefit of,for the purpose of,for long,for real,for @ part,for a change,for the better,for the better
under control,under pressure,under way,under arrest,under construction,under attack,under the guise of,under the influence of,under the weather,under no circumstances,under fire,under threat,under the auspices of,under the terms of,out of control,out of date,out of order,out of place,out of the question,out of reach,out of sight,out of breath,out of the blue,out of work,out of business,out of nowhere,out of stock,out of touch,out of curiosity,out of hand,out of town,to some extent,to a certain extent,to the point,to the point of,to date,to @ surprise,to @ delight,to @ dismay,to @ disappointment,to @ relief,to be honest,to begin with,to say the least,to @ credit,to make matters worse,with regard to,with respect to,with the help of,with the exception of,with ease,with care,without doubt,without a doubt,without fail,without warning,without a trace,without question,within reach,within walking distance,within @ means,over time,over the course of,over the years,over the counter,beyond repair,beyond recognition,beyond belief,beyond doubt,against all odds,against the odds,against @ will,around the clock,around the corner,behind bars,behind the scenes,behind closed doors,behind schedule,off guard,off duty,off the coast of,off limits,upside down,inside out,en route to,as a result of,as a result,as a matter of fact,as a whole,as a rule,as a sign of,as part of,as for,as to,as of,as usual,as follows,as always,as expected,as planned,as promised,as possible,as opposed to,as a means of,as a consequence,as a consequence of,as a last resort,as a matter of,as it were,as yet
a lot of,lots of,a great deal of,a good deal of,a large number of,a great number of,a small number of,a growing number of,a wide range of,a wide variety of,a number of,a variety of,a series of,a couple of,a handful of,a pair of,a piece of,a bit of,a range of,a kind of,a group of,plenty of,dozens of,hundreds of,thousands of,tens of thousands of,hundreds of thousands of,millions of,billions of,one of,most of,many of,some of,none of,all of,each of,both of,several of,much of,half of,part of,the rest of,the majority of,a majority of,any of,neither of,either of,two of,a fraction of,the bulk of,the amount of,the number of,a large amount of,the lack of,the kind of,a sense of,a few of
when it comes to,what's more,more importantly,most importantly,generally speaking,strictly speaking,believe it or not,in no uncertain terms,no matter how,no matter what,no matter where,no matter who,no matter when,no matter,no doubt,no wonder,no sooner,no one else,no exception,sooner or later,more or less,more and more,less and less,better and better,fewer and fewer,if only,if necessary,if possible,if not,only if,what if,let alone,not to mention,as well,had better,would rather,used to,be used to,might as well,may as well,can't help but,cannot help but,can't help,can't wait to,can hardly wait,cannot afford to,can't stand,so much as,such that,given that,provided that,now that,seeing that,in that,except that,ever since,ever since,long before,ever before,the more,the same as,the other way around,the fact that,a sign that,there is no doubt that,there's no doubt that,there is no point in,there's no point in,there is no need to,there's no need to,the day before yesterday,the next day,sort of,kind of,just in case,just as,just about,just like,just because,far from,far away,far and wide,near and far,here and there,sooner than,safe and sound,peace and quiet,trial and error,pros and cons,ups and downs,odds and ends,wear and tear,give and take,rise and fall,loud and clear,sick and tired of,back to back,word of mouth,rule of thumb,point of view,state of the art,way of life,work of art,sense of humor,side effect,side effects,common sense,last minute,a matter of,a waste of,a sense of humor,in the making,easier said than done,better late than never,practice makes perfect,first come first served,time after time,year after year,day after day,night after night,week after week,one after another,one another,each other,at each other,day and night,year round,all year round,worth it,worth the,well known,well aware of,how come,how about,what about,so called,and so on,or so,and so forth,only to,anything but,nothing but,all but,everything but,every other day,every single day
take part in,take care of,take advantage of,take pride in,take into account,take into consideration,take for granted,take it easy,take it for granted,take the lead,take the place of,take @ time,take responsibility for,take charge of,take control of,take a break,take a look at,take a look,take a deep breath,take a risk,take a chance,take a seat,take a nap,take a stand,make fun of,make use of,make sure,make sure that,make sure of,make up @ mind,make ends meet,make the most of,make the best of,make it,make do with,make a difference,make a living,make a fuss,make sense of,make room for,make way for,get rid of,get used to,get along with,get in touch with,get over,get the hang of,get in the way,get out of hand,keep in mind,keep in touch,keep in touch with,keep an eye on,keep track of,keep pace with,keep up with,keep away from,keep @ word,come up with,come to terms with,come to an end,come to @ senses,come into being,come into play,come to light,come to life,come in handy,come of age,come to @ mind,come to mind,come true,put up with,put an end to,put off,put pressure on,put into practice,put in place,put @ mind to,look forward to,look down on,look up to,look back on,go hand in hand,go to great lengths,go out of @ way,go on strike,go through with,go without saying,go to waste,go to extremes,give birth to,give rise to,give way to,give it a try,give it a shot,give @ all,give up on,set foot in,set foot on,set up,set an example,set sail,set the stage for,set the table,set fire to,lose sight of,lose touch with,lose track of,lose @ temper,lose @ way,lose @ mind,catch sight of,catch up with,catch @ breath,catch @ eye,pay attention to,pay tribute to,pay the price,pay a visit to,run out of,run into trouble,run the risk of,run short of,fall in love with,fall in love,fall short of,fall short,fall victim to,fall behind,bring to an end,bring to life,bring to light,bear in mind,have in common,have nothing to do with,has nothing to do with,had nothing to do with,have to do with,have something to do with,have a hard time,have a good time,have no choice but to,have no idea,have a say in,have trouble with,play a ~ role in,play a role in,plays a ~ role in,play a ~ part in,do without,do away with,do @ best,do more harm than good,do one's best,stand up for,stand in the way,stand out from,live up to,live on,cut down on,cut back on,break down,break out,break the ice,break into tears,burst into tears,burst into laughter,burst out laughing,drop out of,hold on to,hold back,lead to,lead the way,let go of,let go,lose heart,get to know,let @ down,pass away,pull @ leg,save face,see eye to eye,sleep on it,speak @ mind,stick to,stick with,throw away,turn a blind eye to,turn a blind eye,turn out,use up,watch out for,watch out,work out,worn out,shed light on,cast doubt on,lay the groundwork for,pave the way for,pave the way,add fuel to,call it a day,cost a fortune,cross @ mind,hit the road,jump to conclusions,kill two birds with one stone,leave no stone unturned,learn by heart,learn the hard way,once and for all,over the moon,ring a bell,see to it that,spread the word,stay in touch,stay in shape,think twice,think outside the box,under the table,wait and see,feel free to,feel sorry for,feel like,feel at home,turn to,think highly of,think of,be on the lookout,be about to,be able to,is about to,rest assured,bide @ time,face the music,follow in the footsteps of,follow in @ footsteps,from head to toe,from all walks of life,the tip of the iceberg,a piece of cake,a blessing in disguise,a far cry from,a stone's throw,the last straw,second to none,few and far between,the ins and outs,high and low,by leaps and bounds,through thick and thin,in full swing,in the spotlight,in the dark,in hot water,on thin ice,in the same boat,on cloud nine,up in the air,down to earth,out of the woods,at the drop of a hat,at the last minute,at the crack of dawn,at a glance,at first glance,at first sight,at a distance,at the moment,for the moment,at the forefront of,at the center of,at the core of,at the request of,at the start of,on the horizon,in the vicinity of,in the distance,in the background,in the open,in the lead,in bloom,in season,in tune with,in tune,in unison,in awe,in awe of,in disbelief,in disguise,in favor,in force,in office,in orbit,in session,in style,in the works,in vogue,in bad shape,on the surface,on the table,at full speed,to and fro,to no avail,to the fullest,to the letter,to this day,up to date,up to now,until now,so to speak,that is to say,other than that,not at all,not yet,nothing more than,little more than,nowhere to be found,nothing to do with,needless to say,to tell the truth,on the brink,on the verge
""".replace("\n", ",")
IDIOM = [x.strip() for x in IDIOM.split(",") if x.strip()]
IDIOM_N = S("half of,part of,on top of @,make it,in that,at a time,worth the,only to,the same as,any of,two of,just about,just as,on the table,in the open,on the ground,on both sides of,by turns,the next day,in history,not yet,if not,the more,up and down,in all")   # 太自由，不標
IDIOM_M = S("more than,less than,all of,some of,both of,each of,just like,each other,one another,as if,as though,so that,at first,in line,at work,at the end of,at the edge of,at the bottom of,at the top of,at the beginning of,at the start of,at the time of,at the age of,a group of,a piece of,a pair of,a sense of,the lack of,the kind of,the number of,the amount of,in the middle of,next to,in front of,close to,at least,far away,the rest of,as well,over the years,out of,up to,many of,much of,if possible,at home,all day long,ever since,just because,even if,even though,on the way,in place,in use,by hand,in the distance,at the moment,in pain,in fear,in silence,in shock,in surprise")
P_Y_EXTRA = S("en masse")

# 動詞＋on／in／over… 當副詞用的片語動詞（2026-12-24 第 5 輪：之前被當成地點時間，整類教成「不是」）
PHV = S("carry on,hold on,move on,take on,turn on,put on,catch on,come on,get on,go on,keep on,bring on,sign on,switch on,stay on,log on,look on,pass on,drag on,press on,try on,live on,latch on,wear on,cheer on,urge on,lead on,give in,set in,log in,take in,bring in,step in,check in,call in,weigh in,kick in,drop in,fill in,break in,fit in,tune in,hand in,turn in,settle in,cut in,close in,cave in,sink in,plug in,move in,trade in,cash in,pitch in,chip in,barge in,put in,come in,get in,let in,sign in,join in,phone in,zone in,zero in,rope in,usher in,rake in,bring about,come about,go about,set about,leave behind,fall behind,lag behind,stay behind,pull over,boil over,spill over,start over,take over,hand over,turn over,win over,fall over,knock over,talk over,think over,blow over,cross over,carry over,roll over,cut through,follow through,pull through,fall through,get through,go through,come through,push through,see through,break through,stop by,drop by,get by,go by,pass by,stand by,come by,get around,turn around,look around,come around,stick around,mess around,play around,go around,sit around,wait around,shop around,get along,come along,go along,play along,tag along,get across,come across,put across")
V3_Y = S("go on to,move on to,hold on to,hang on to,catch on to,latch on to,pass on to,close in on,zero in on,weigh in on,cash in on,check in on,look in on,step in for,fill in for,move in with,check in with,fit in with,give in to,cave in to,tune in to,log in to,log on to,turn over to,hand over to,win over to,take over from,take over as,get along with,go along with,play around with,mess around with,get on with,carry on with,go through with,follow through on,follow through with,go on with")

# 第 6 輪（2026-12-24）：以前「沒列進清單、出現 3 次以上」一律當反例，把很多片語教錯；逐一重判後補上。*_Q 是拿不準的，不計分
V_Y |= X("""
against: work go rule
as: resign rank come
at: scoff
for: appeal speak pray argue brace clamor live
from: receive secede detract profit reel
into: come ram venture cross slam
of: accuse
to: accord advance succumb allude defect explain compare adjust propose
with: clash reunite contend collude engage grapple commiserate charge stick side connive wrestle
about: gossip rave
on: eavesdrop collaborate choke blame
over: feud
""")
V_Q = X("""
at: strike start
for: mean rush pass declare stop die use travel plan press
from: work get know pass miss come
into: smash spill call harden sign climb
of: come
to: improve drop deliver confirm decide keep answer
toward: lean
with: travel leave react reply join celebrate keep follow perform
as: appear remain
on: speak dine continue train fall
over: settle carve
through: struggle live
""")
PAS_Y |= X("""
against: ruled
as: used served billed appointed elected touted quoted labeled classified named designated hired resigned marketed confirmed
for: set scheduled called asked hoped convicted wanted slated reserved sued designed meant needed shortlisted jailed fined
from: released removed barred suspended learned heard stolen evacuated prohibited retired recovered eliminated emerged withdrawn rescued suffered drawn
into: broken transformed translated put inducted integrated evolved crossed developed moved gone
of: dreamed informed spoken
to: sent led returned moved added come delivered rushed admitted donated presented transferred invited reported agreed shifted promoted contributed submitted applied lied treated sold appealed elected appointed objected responded lost introduced happened extended addressed assigned
with: met dealt struggled involved shared tasked treated fitted littered combined partnered reunited worked greeted left
""")
PAS_Q = X("""
as: introduced projected announced
for: planned issued held named approved recorded paid prepared
from: syndicated seen formed recalled gone
into: taken thrown carved poured
to: brought transported closed opened risen handed charged headed held made put cut dropped posted
with: tied finished hit done set
""")
N_Y |= X("""
about: detail conversation book argument comment joke talk decision conclusion
against: charge case lawsuit complaint action threat
for: application deadline consequence requirement plea nomination bid compensation potential replacement enthusiasm penalty proposal
from: departure recovery
on: research discussion sanction tariff spending agreement view opinion crackdown verdict grip update
over: win lead quarrel outrage fight
to: ambassador tie link opposition donation transition testament blow path adviser ticket
with: talk collaboration tie relation battle clash association familiarity negotiation consultation fight discussion tension
""")
N_Q = X("""
about: theory speech thing
against: strike attack
for: option budget strategy standard contract base challenge fee criticism
from: break call
of: sense layer set wave row possibility example habit understanding idea fear memory combination list group form importance possession
on: work policy take vote compromise essay statement
to: call move regard road warning door payment
with: issue experiment line touch
""")
NTO_Y |= S("option,struggle,conspiracy,license,offer,courage,confidence")
ATO_Y |= S("excited,surprised,happy,glad,delighted,pleased,lucky,careful,qualified")
PASTO_Y |= S("cleared,hired,sought,thrilled,learned,assigned,guaranteed,opted,trained,preferred,pledged,promised,paid,equipped,attempted")

# 第 7 輪（2026-12-24）：小修，只補試用時漏抓的
V_Y |= X("to: transport\nfrom: date")
PAS_Y |= X("to: transported\nin: reborn\ninto: reborn\nas: reborn"); PAS_Q -= {"transported to"}
A_Y |= X("in: reborn\ninto: reborn\nas: reborn")
VN_Y |= S("eliminate need,remove need")   # eliminate the need for 整串標；reduce／stress the need for 仍只標 need for

# 第 8 輪（2026-12-24）：學測、模擬考看出來漏掉的固定說法
IDIOM += [x.strip() for x in """work wonders,do wonders,for the sole purpose of,do well to,a good fit for,take it upon ~ to,have the upper hand,have an upper hand,gain the upper hand,in the near future,only time will tell,time will tell,
to a great degree,to a great extent,to some extent,to a certain degree,to a certain extent,there is no denying,there's no denying,bear the name of,take sides,have @ mind set on,a large sum of,out of this world,along the way,take @ eyes off,
in conclusion,gain insight into,gain insights into,in a word,here to stay,have yet to,think it over,set @ sights on,legend has it that,on the payroll,in so doing,in the short term,in the long term,on the bright side,a fine line between,
before long,from a distance,make inquiries,gain a competitive edge,have an edge over,run counter to,set the stage for,to the naked eye,with the naked eye,capture the imagination of,fire the imagination of,under the guidance of,take the initiative to,
for generations to come,make a reservation,on the rise,under the threat of,get sick,hold true,take precedence over,take priority over,at @ peak,find my way,find your way,find his way,find her way,find its way,find our way,find their way,one at a time""".replace("\n", "").split(",")]
A_Y |= X("of: mindful\nfor: noted"); PAS_Y |= X("for: noted\nin: trapped"); V_Y |= X("in: originate")
# 第 4 輪的過濾用舊模型挑，舊模型不認得的固定說法被當成不可靠而丟掉；意思明確的這些一律保留
KEEP = S("""last minute,on the house,day and night,a sign that,for long,for real,off the coast of,in hot water,above all,over the counter,in this way,in orbit,for certain,if necessary,at a distance,spread the word,year after year,let alone,year round,in debt,by law,
what's more,in many ways,after all,not to mention,every single day,up in the air,for free,set fire to,in the making,the tip of the iceberg,for its part,for his part,for their part,without question,and so on,in style,most importantly,more importantly,for a change,
in season,as promised,to a certain extent,to some extent,once and for all,lay the groundwork for,on business,at most,by chance,at large,against his will,against their will,against her will,in the end,point of view,would rather,bide their time,set the stage for,
have a say in,in half,can't wait to,for the better,peace and quiet,here and there,on the horizon,worth it,hit the road,pros and cons,wait and see,for fear of,day after day,call it a day,do without,at the end of the day,in no time,to their credit,the last straw,from then on,had better""")

def judge(key, count=1):
    kind, body = key.split("|", 1); w = body.split(" ")
    if kind == "prt": return "y" if body in PHV or body in V_Y else "n" if body in V_N else "?"   # 副詞用法：沒列到的不計分
    if kind in ("v", "vp") and body in PHV and body not in V_Y: return "?"   # 後面有受詞：可能是片語（go on a trip），也可能是時間地點（held on Monday）
    if kind in ("v", "vp"):
        if body in V_N: return "n"
        if w[-1] in PRT: return "y"
        if body in V_M or body in V_Q: return "?"
        if body in V_Y: return "y"
        return "n" if count >= 3 or w[-1] in LOC else "?"
    if kind == "v3" and w[1] not in PRT: return "y" if body in V3_Y else "?"
    if kind == "v3": return "y" if w[1] in PRT and w[2] in V3P else "n"
    if kind == "pas":
        if body in PAS_Y: return "y"
        if body in PAS_Q: return "?"
        return "n" if count >= 3 or w[-1] in LOC or w[-1] == "by" else "?"
    if kind == "vto": return "y" if w[0] in VTO_Y else "?" if w[0] in VTO_M else "n"
    if kind == "pasto": return "y" if w[0] in PASTO_Y else "?"
    if kind == "ato": return "y" if w[0] in ATO_Y else "n" if w[0] in ATO_N else "?"
    if kind == "nto": return "y" if w[0] in NTO_Y else "n" if w[0] in NTO_N else "?"
    if kind == "a":
        if body in A_Y: return "y"
        return "n" if body in A_N or w[-1] in LOC else "?"
    if kind == "n":
        if body in N_Y: return "y"
        if body in N_M or body in N_Q: return "?"
        return "n" if count >= 5 or w[-1] in LOC or w[-1] == "of" else "?"
    if kind in ("vn", "va"): return "?" if body in VN_M else "y" if body in VN_Y else "n"
    if kind == "vnp": return "y" if " ".join(w[:2]) in VN_Y and w[2] in ("of", "in", "to", "for", "on", "with", "about", "into", "from") else "n"
    return "n"   # p、p3：只認固定說法清單
LOC = S("under,during,near,until,before,beneath,beside,behind,above,below,between,among,inside,outside,within,past,onto,since,amid,throughout,when,while,that,if,because,after")
V3P = S("to,with,of,for,on,from,in,against,at,as")
