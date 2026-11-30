"""Render a labeled design reference, NOT a simulator or device screenshot."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
S = 2
W,H = 1500,1180
canvas = Image.new('RGB',(W*S,H*S),'#EAF0E5')
d = ImageDraw.Draw(canvas)
REG = Path('C:/Windows/Fonts/msyh.ttc')
BOLD = Path('C:/Windows/Fonts/msyhbd.ttc')
INK='#193523'; MUTED='#727D71'; LIME='#C9F58A'; BG='#F6F7F2'; ACCENT='#285C32'

def font(n,b=False): return ImageFont.truetype(str(BOLD if b else REG),round(n*S))
def box(bounds,fill,r=20,outline=None,width=1):
    d.rounded_rectangle(tuple(round(v*S) for v in bounds),radius=round(r*S),fill=fill,outline=outline,width=width*S)
def text(x,y,value,size=16,fill=INK,b=False,anchor=None):
    d.text((round(x*S),round(y*S)),value,font=font(size,b),fill=fill,anchor=anchor,spacing=5*S)
def line(points,fill,width=1): d.line([(round(x*S),round(y*S)) for x,y in points],fill=fill,width=round(width*S),joint='curve')
def circle(x,y,r,fill,outline=None): d.ellipse(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),fill=fill,outline=outline,width=S)
def symbol(x,y,name,size=20,color=ACCENT):
    a=size/2
    if name=='book':
        box((x-a*.7,y-a,x+a*.7,y+a),None,2,color)
        for dy in [-.35,.15,.6]: line([(x-a*.4,y+a*dy),(x+a*.35,y+a*dy)],color,1)
    elif name=='arrows':
        line([(x-a,y-a*.3),(x+a,y-a*.3),(x+a*.55,y-a*.7)],color,1.4)
        line([(x+a,y+a*.3),(x-a,y+a*.3),(x-a*.55,y+a*.7)],color,1.4)
    elif name=='sliders':
        for i in [-1,0,1]:
            xx=x+i*a*.7
            line([(xx,y-a),(xx,y+a)],color,1.3)
            circle(xx,y+(.35 if i!=0 else -.35)*a,a*.22,BG,color)
    elif name=='cup':
        box((x-a*.7,y-a*.5,x+a*.4,y+a*.6),None,3,color)
        box((x+a*.4,y-a*.2,x+a*.9,y+a*.3),None,3,color)
        line([(x-a*.7,y+a*.85),(x+a*.7,y+a*.85)],color,1.3)
    elif name=='food':
        line([(x-a*.5,y-a),(x-a*.5,y+a)],color,1.3)
        for xx in [-.8,-.5,-.2]: line([(x+a*xx,y-a),(x+a*xx,y-a*.3)],color,1.2)
        line([(x-a*.8,y-a*.3),(x-a*.2,y-a*.3)],color,1.2)
        line([(x+a*.5,y-a),(x+a*.2,y+a*.1),(x+a*.5,y+a*.1),(x+a*.5,y+a)],color,1.5)
    elif name=='arrow':
        line([(x-a*.6,y+a*.6),(x+a*.6,y-a*.6),(x+a*.6,y+a*.1)],color,1.5)
        line([(x+a*.6,y-a*.6),(x-a*.1,y-a*.6)],color,1.5)

def avatar(x,y,name,index=0,r=17):
    colors=['#D6EBB8','#C8E5EB','#F5DBB6','#DDD4F1']
    circle(x,y,r,colors[index%4], '#FFFFFF')
    text(x,y-1,name[:1],r*.75,INK,True,anchor='mm')

mark=Image.open(ROOT/'HeZhang/Resources/Assets.xcassets/BrandMark.imageset/BrandMark.png').resize((66*S,66*S))
mask=Image.new('L',mark.size)
ImageDraw.Draw(mask).rounded_rectangle((0,0,66*S,66*S),radius=19*S,fill=255)
canvas.paste(mark,(85*S,62*S),mask)
text(169,60,'合账',37,b=True)
text(171,111,'HÉZHÀNG  /  一起花，轻松分。',13,MUTED)
text(1413,70,'原生 SwiftUI · 浅深色自适应',16,ACCENT,True,anchor='ra')
text(1413,105,'布局与配色设计参考 · 非模拟器 / 真机截图',12,MUTED,anchor='ra')


def phone(x,label,active=0):
    y=170; w=360; h=900
    shadow=Image.new('RGBA',canvas.size)
    sd=ImageDraw.Draw(shadow)
    sd.rounded_rectangle(((x-4)*S,(y+12)*S,(x+w+4)*S,(y+h+18)*S),radius=54*S,fill=(34,56,36,35))
    canvas.paste(Image.alpha_composite(canvas.convert('RGBA'),shadow.filter(ImageFilter.GaussianBlur(16*S))).convert('RGB'))
    global d
    d=ImageDraw.Draw(canvas)
    box((x-7,y-7,x+w+7,y+h+7),'#223126',56)
    box((x,y,x+w,y+h),BG,49)
    text(x+29,y+19,'9:41',12,b=True)
    box((x+130,y+13,x+230,y+39),'#142019',18)
    for i in range(3): box((x+w-67+i*4,y+28-i*2,x+w-65+i*4,y+33),INK,1)
    box((x+w-47,y+24,x+w-29,y+33),None,2,INK)
    box((x+w-45,y+26,x+w-33,y+31),INK,1)
    text(x+22,y+64,'HÉZHÀNG',9,MUTED,True)
    text(x+w/2,y+62,label,16,b=True,anchor='ma')
    # A system-material-inspired reference; real glass is rendered by iOS.
    box((x+21,y+h-77,x+w-21,y+h-18),'#EDF0E8',28, '#FFFFFF')
    names=['账本','结算','设置']; icons=['book','arrows','sliders']
    for i in range(3):
        cx=x+74+i*106
        if i==active: box((cx-43,y+h-72,cx+43,y+h-23),'#DFE8D8',23)
        symbol(cx,y+h-54,icons[i],17,ACCENT if i==active else MUTED)
        text(cx,y+h-37,names[i],9,ACCENT if i==active else MUTED,True,anchor='ma')
    box((x+121,y+h-10,x+239,y+h-6),'#2D382D',2)
    return x+22,y+104,w-44

# Ledger overview.
x,y,w=phone(100,'合账')
text(x,y,'11 月 30 日，星期一',11,MUTED)
text(x,y+27,'一起花，轻松分。',25,b=True)
box((x,y+83,x+w,y+330),LIME,27)
text(x+20,y+103,'海边周末 · 演示',13,b=True)
text(x+w-20,y+105,'CNY',9,ACCENT,True,anchor='ra')
text(x+20,y+150,'这本账，一共花了',12,ACCENT)
text(x+20,y+177,'¥ 559.01',39,b=True)
line([(x+20,y+244),(x+w-20,y+244)],'#A8CE83')
for i,n in enumerate(['小林','阿宁','小满','乐乐']): avatar(x+34+i*26,y+278,n,i,15)
text(x+w-20,y+264,'4 人同行 · 3 笔记录',10,INK,True,anchor='ra')
text(x+w-20,y+284,'待结算 ¥214.49',10,ACCENT,anchor='ra')
text(x,y+354,'每一笔，都算数',17,b=True)
text(x+w,y+360,'3 笔',10,MUTED,anchor='ra')
for i,n in enumerate(['全部','餐饮','交通','住宿']):
    xx=x+i*76
    box((xx,y+391,xx+63,y+422),ACCENT if i==0 else '#FFFFFF',16)
    text(xx+31,y+399,n,11,'#FFFFFF' if i==0 else MUTED,i==0,anchor='ma')
text(x,y+439,'今天',10,MUTED)
for i,(title,subtitle,amount,color,glyph) in enumerate([
    ('两个人的咖啡','小满垫付 · 2 人 AA','65.01','#F1DEC3','cup'),
    ('去海边的车费','阿宁垫付 · 4 人 AA','126.00','#D2E8ED','arrow'),
    ('周末一起吃火锅','小林垫付 · 4 人 AA','368.00','#F1DEC3','food')]):
    yy=y+463+i*65
    box((x,yy,x+45,yy+45),color,15)
    symbol(x+22,yy+22,glyph,19,INK)
    text(x+57,yy+2,title,12,b=True)
    text(x+57,yy+25,subtitle,9,MUTED)
    text(x+w,yy+10,'¥'+amount,12,b=True,anchor='ra')
box((x,y+656,x+w,y+703),LIME,18)
text(x+w/2,y+669,'＋  记一笔',14,b=True,anchor='ma')

# Expense editor.
x,y,w=phone(570,'记下这一笔')
box((x,y,x+w,y+132),'#FCFDF9',23,'#FFFFFF')
text(x+17,y+15,'垫付金额',12,MUTED)
text(x+17,y+40,'¥ 368.00',39,b=True)
text(x+17,y+101,'人民币 · 最多两位小数',9,MUTED)
text(x,y+155,'这笔花在哪里？',17,b=True)
box((x,y+191,x+w,y+238),'#FFFFFF',17)
text(x+14,y+203,'周末一起吃火锅',13,b=True)
for i,title in enumerate(['餐饮','交通','住宿','购物','娱乐','其他']):
    xx=x+(i%3)*108; yy=y+251+(i//3)*43
    box((xx,yy,xx+100,yy+35),LIME if i==0 else '#FFFFFF',12)
    text(xx+50,yy+9,title,11,INK if i==0 else MUTED,i==0,anchor='ma')
text(x,y+353,'谁先垫付',17,b=True)
for i,n in enumerate(['小林','阿宁','小满','乐乐']):
    xx=x+i*82
    box((xx,y+390,xx+70,y+470),'#E8EFDF' if i==0 else '#FFFFFF',18)
    avatar(xx+35,y+417,n,i,18)
    text(xx+35,y+445,n,10,anchor='ma')
text(x,y+494,'一起分的人',17,b=True)
text(x+w,y+501,'已选 4 / 4 人',10,MUTED,anchor='ra')
for i,n in enumerate(['小林','阿宁','小满','乐乐']):
    avatar(x+28+i*84,y+548,n,i,19)
    text(x+28+i*84,y+574,'¥92.00',10,anchor='ma')
text(x,y+609,'精确到分，零头按成员顺序分配。',10,MUTED)
box((x,y+656,x+w,y+703),LIME,18)
text(x+w/2,y+669,'保存账单',14,b=True,anchor='ma')

# Settlement plan.
x,y,w=phone(1040,'结算',1)
text(x,y,'账算清，',28,b=True)
text(x,y+41,'下次还一起。',28,b=True)
text(x,y+91,'海边周末 · 演示',11,MUTED)
box((x,y+129,x+w,y+248),'#FFFFFF',25)
text(x+18,y+145,'还需要转账',12,MUTED)
text(x+18,y+174,'¥214.49',32,b=True)
text(x+18,y+219,'不是新增消费，只是把垫付还清。',9,MUTED)
text(x,y+272,'这样转，就清楚了',17,b=True)
text(x+w,y+277,'3 笔建议',10,MUTED,anchor='ra')
for i,(fromname,to,amt,fi,ti) in enumerate([('乐乐','小林','123.50',3,0),('小满','小林','88.49',2,0),('小满','阿宁','2.50',2,1)]):
    yy=y+313+i*117
    box((x,yy,x+w,yy+104),'#FFFFFF',20)
    avatar(x+32,yy+29,fromname,fi,16)
    avatar(x+w-32,yy+29,to,ti,16)
    text(x+32,yy+50,fromname,9,anchor='ma')
    text(x+w-32,yy+50,to,9,anchor='ma')
    text(x+w/2,yy+14,'¥'+amt,19,b=True,anchor='ma')
    line([(x+63,yy+47),(x+w-65,yy+47)],'#B5CBAD')
    text(x+w/2,yy+70,'记录已转账',11,ACCENT,True,anchor='ma')
text(x,y+677,'仅记录线下转账，不会发起实际付款。',10,MUTED)

text(750,1094,'2–6 人 AA    /    一人垫付    /    整数分精算    /    本地备份    /    更新下载与分享',15,ACCENT,anchor='ma')
text(750,1134,'界面由原生 SwiftUI 实现；玻璃控件最终效果以 iOS 26 实机为准。示例金额均为演示数据。',11,MUTED,anchor='ma')
path=ROOT/'docs/design-preview.png'
path.parent.mkdir(parents=True,exist_ok=True)
canvas.resize((W,H),Image.Resampling.LANCZOS).save(path)
print('Wrote labeled design reference:',path)
