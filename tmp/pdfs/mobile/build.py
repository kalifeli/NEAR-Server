from pathlib import Path
import re, html
from PIL import Image as PILImage
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak, Image, Table, TableStyle, KeepTogether, Preformatted
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.pagesizes import A4
from pypdf import PdfReader
base=Path(__file__).resolve().parent
out=base.parents[2]/'output/pdf/Jain_2018_conversazioni_mobili_traduzione_e_analisi_NEAR.pdf'
out.parent.mkdir(parents=True, exist_ok=True)
for name,fn in [('Arial','Arial.ttf'),('Arial-Bold','Arial Bold.ttf'),('Arial-Italic','Arial Italic.ttf')]:
    pdfmetrics.registerFont(TTFont(name,'/System/Library/Fonts/Supplemental/'+fn))
pdfmetrics.registerFontFamily('Arial',normal='Arial',bold='Arial-Bold',italic='Arial-Italic',boldItalic='Arial-Bold')
styles=getSampleStyleSheet()
styles.add(ParagraphStyle(name='Body',fontName='Arial',fontSize=10.3,leading=15.1,spaceAfter=8.5))
styles.add(ParagraphStyle(name='Part',fontName='Arial-Bold',fontSize=22,leading=28,textColor=colors.HexColor('#193b50'),spaceAfter=22))
styles.add(ParagraphStyle(name='Section',fontName='Arial-Bold',fontSize=15,leading=20,textColor=colors.HexColor('#193b50'),spaceBefore=16,spaceAfter=9,keepWithNext=True))
styles.add(ParagraphStyle(name='Sub',fontName='Arial-Bold',fontSize=11.4,leading=16,spaceBefore=10,spaceAfter=7,keepWithNext=True))
styles.add(ParagraphStyle(name='CaptionIt',fontName='Arial',fontSize=9,leading=12.5,spaceAfter=12))
styles.add(ParagraphStyle(name='CellIt',fontName='Arial',fontSize=8,leading=11))
styles.add(ParagraphStyle(name='RefIt',fontName='Arial',fontSize=8.5,leading=11.5,spaceAfter=5))
styles.add(ParagraphStyle(name='CodeIt',fontName='Courier',fontSize=8,leading=11,spaceAfter=12))
def clean(s):
    return s.replace('\u2013','-').replace('\u2014','-').replace('\u2011','-').replace('\u00ad','').replace('\x02','')
def p(s,style='Body'):
    return Paragraph(html.escape(clean(s)),styles[style])
W=A4[0]-104
story=[]
# Copertina
story += [Spacer(1,35),p('Sottotitoli in realtà aumentata e conversazioni in movimento','Part'),p('Traduzione italiana e analisi per la tesi NEAR','Section'),Spacer(1,16),p('Paper di riferimento','Sub'),p('Dhruv Jain, Rachel Franz, Leah Findlater, Jackson Cannon, Raja Kushalnagar e Jon Froehlich (2018). Towards Accessible Conversations in a Mobile Context for People who are Deaf and Hard of Hearing. ASSETS ’18, pp. 81-92.'),p('DOI: 10.1145/3234695.3236362'),Spacer(1,20),p('Contenuto del documento','Sub'),p('Parte I - Traduzione del testo, con tabelle e figure, seguita dai riferimenti bibliografici originali.'),p('Parte II - Analisi critica, indicazioni per lo stato dell’arte di NEAR, esempio di testo per la tesi e bibliografia BibTeX essenziale.'),Spacer(1,20),p('Traduzione non ufficiale per studio personale. Le considerazioni della Parte II sono separate dalle affermazioni degli autori. Preparato il 25 novembre 2026.'),PageBreak()]
# figure crops coordinates on rendered source pages
crops={1:('01',(599,305,1057,605)),2:('04',(100,114,1057,382)),3:('07',(100,117,553,328)),4:('08',(599,113,1057,469))}
captions={1:'Figura 1. Il primo autore prova due opzioni nel prototipo HoloLens: (a) testo a distanza fissa dagli occhi, qui 4 m; (b) testo proiettato automaticamente su una superficie, qui il pavimento.',2:'Figura 2. Immagini mostrate nello Studio 1 per guidare il confronto tra tre possibili dispositivi di sottotitolazione in tempo reale: telefono, smartwatch e HMD.',3:'Figura 3. Schizzi dei partecipanti. (a) P5 integra parlato-testo e GPS dell’auto per ridurre il sovraccarico di più dispositivi. (b) P2 propone uno schermo da polso più leggibile di uno smartwatch e più portatile di smartphone o HMD.',4:'Figura 4. Esempi dallo Studio 2: (a) R7 segue la conversazione guardando avanti; (b) R8 usa il corrimano per guidare il movimento, trovando difficile affrontare le scale con HoloLens; (c) R4, che preferisce la comunicazione orale, guarda l’interlocutore anziché i sottotitoli.'}
def figure(n):
    pg,box=crops[n]
    im=PILImage.open(base/f'original-{pg}.png').crop(box)
    dest=base/f'figure-{n}.png';im.save(dest)
    width=W if n==2 else min(W,370)
    img=Image(str(dest),width=width,height=width*im.height/im.width)
    return KeepTogether([Spacer(1,8),img,Spacer(1,7),p(captions[n]+' Immagine riprodotta dal paper originale.','CaptionIt')])
def table(rows,widths):
    arr=[[p(str(x),'CellIt') for x in row] for row in rows]
    t=Table(arr,colWidths=widths,repeatRows=1,hAlign='LEFT')
    t.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#e6eef2')),('VALIGN',(0,0),(-1,-1),'TOP'),('LINEBELOW',(0,0),(-1,0),.6,colors.HexColor('#7994a3')),('ROWBACKGROUNDS',(0,1),(-1,-1),[colors.white,colors.HexColor('#f6f8fa')]),('LEFTPADDING',(0,0),(-1,-1),5),('RIGHTPADDING',(0,0),(-1,-1),5),('TOPPADDING',(0,0),(-1,-1),5),('BOTTOMPADDING',(0,0),(-1,-1),5)]))
    return t
rows1=[['ID','Età','Genere','Perdita uditiva','Lettura labiale','Preferenza','Parlato compreso'],['P1, R1',23,'F','Profonda','Sì','Segni','41-60%'],['P2, R5',18,'ND','Profonda','Sì','Verbale','>81%'],['P3, R3',24,'F','Profonda','Sì','Orale','41-60%'],['P4',55,'M','Grave','Sì','Segni','41-60%'],['P5',32,'F','Profonda','No','Segni','<20%'],['P6',21,'F','Lieve','No','Orale','>81%'],['P7',28,'M','Profonda','Sì','Segni','41-60%'],['P8',35,'F','Profonda','Sì','Segni','61-80%'],['P9',66,'M','Profonda','Sì','Segni','>81%'],['P10, R4',32,'M','Grave','Sì','Orale','61-80%'],['P11, R2',23,'F','Moderata','Sì','Segni','61-80%'],['P12, R6',57,'M','Profonda','No','Segni','<20%'],['R7',28,'F','Profonda','No','Segni','<20%'],['R8',31,'F','Profonda','Sì','Segni','41-60%'],['R9',28,'F','Profonda','Sì','Segni','41-60%'],['R10',54,'F','Profonda','Sì','Segni','21-40%']]
rows2=[['Dispositivo','Cammino','Trasporti (bus, auto)','Attività ricreative'],['HMD','Tutti tranne P5','P1, P2, P4, P8, P9, P12','P2, P4, P7, P9, P12'],['Telefono','P5','P3, P5, P10, P11','P3, P5, P10, P11'],['Orologio','-','P6','-']]
bib='''@inproceedings{jain2018_mobile_conversations,
  author = {Jain, Dhruv and Franz, Rachel and
            Findlater, Leah and Cannon, Jackson and
            Kushalnagar, Raja and Froehlich, Jon},
  title = {Towards Accessible Conversations in a Mobile
           Context for People who are Deaf and Hard of Hearing},
  booktitle = {ASSETS '18},
  year = {2018},
  pages = {81--92},
  doi = {10.1145/3234695.3236362}
}'''
bibk='''@inproceedings{kafle_huenerfauth_2016,
  author = {Kafle, Sushant and Huenerfauth, Matt},
  title = {Effect of Speech Recognition Errors on Text
           Understandability for People who are Deaf
           or Hard of Hearing},
  booktitle = {SLPAT 2016},
  year = {2016},
  pages = {20--25},
  doi = {10.21437/SLPAT.2016-4}
}'''
def consume(txt):
    for line in txt.splitlines():
        line=line.strip()
        if not line: continue
        if line.startswith('!FIG'):story.append(figure(int(line[-1])))
        elif line=='!TABLE1':
            story.extend([p('Tabella 1. Partecipanti agli Studi 1 (P) e 2 (R). ND: non dichiarato. Le percentuali riguardano il parlato compreso nelle conversazioni orali. Le etichette “verbale” e “orale” riprendono la distinzione testuale dell’originale.','CaptionIt'),table(rows1,[58,27,43,74,65,62,W-329]),Spacer(1,10)])
        elif line=='!TABLE2':
            story.extend([p('Tabella 2. Preferenze dichiarate per dispositivo nei diversi contesti. I trattini indicano celle vuote nell’originale.','CaptionIt'),table(rows2,[65,105,160,W-330]),Spacer(1,10)])
        elif line=='!BIB':story.append(Preformatted(bib,styles['CodeIt']))
        elif line=='!BIBKAFLE':story.append(Preformatted(bibk,styles['CodeIt']))
        elif line.startswith('### '):story.append(p(line[4:],'Sub'))
        elif line.startswith('## '):
            if line.startswith('## 8. Bibliografia'): story.append(PageBreak())
            story.append(p(line[3:],'Section'))
        elif line.startswith('# '):story.append(p(line[2:],'Part'))
        else:story.append(p(line))
consume((base/'traduzione.txt').read_text())
story.append(PageBreak());story.append(p('Riferimenti bibliografici del paper originale','Section'))
story.append(p('Numerazione conservata. Titoli e dati sono mantenuti in lingua originale; non si tratta di nuove fonti verificate autonomamente per la tesi.','CaptionIt'))
s=(base/'source.txt').read_text().split('=== PAGE 11 ===')[1]
s=re.sub(r'=== PAGE 12 ===','',s)
s=re.sub(r'Session 2: Supporting Speech\s*ASSETS’18, October 22–24, 2018, Galway, Ireland\s*9[12]','',s)
s=s.replace('REFERENCES','',1)
items=re.split(r'(?m)^\s*(\d{1,2})\.\s+',s)
for j in range(1,len(items),2):
    ref=re.sub(r'\s+',' ',items[j+1]).strip()
    story.append(p(items[j]+'. '+ref,'RefIt'))
story.append(PageBreak());consume((base/'analisi.txt').read_text())
def footer(c,d):
    c.setStrokeColor(colors.HexColor('#cbd5db'));c.line(52,43,A4[0]-52,43)
    c.setFillColor(colors.HexColor('#52626b'));c.setFont('Arial',8)
    c.drawString(52,29,'Jain et al., 2018 | Traduzione non ufficiale e analisi per NEAR')
    c.drawRightString(A4[0]-52,29,str(d.page))
    if d.page>1:
        c.setFont('Arial',8);c.drawString(52,A4[1]-31,'Conversazioni accessibili in contesti di mobilità')
doc=SimpleDocTemplate(str(out),pagesize=A4,rightMargin=52,leftMargin=52,topMargin=53,bottomMargin=58,title='Conversazioni accessibili in mobilità - Traduzione e analisi per NEAR',author='Traduzione non ufficiale del paper di Jain et al. (2018)')
doc.build(story,onFirstPage=footer,onLaterPages=footer)
r=PdfReader(out)
print(out);print('Pages:',len(r.pages));print('Words:',sum(len(pg.extract_text().split()) for pg in r.pages))
(base/'jain2018_mobile_conversations.bib').write_text(bib+'\n')
