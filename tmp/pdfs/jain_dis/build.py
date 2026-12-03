from pathlib import Path
import html,re
from PIL import Image as PI, ImageDraw
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak, Image, Table, TableStyle, KeepTogether, Preformatted
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from pypdf import PdfReader
base=Path(__file__).resolve().parent
out=base.parents[2]/'output/pdf/Jain_DIS2018_HoloLens_traduzione_italiana_con_immagini.pdf'
for name,fn in [('Arial','Arial.ttf'),('Arial-Bold','Arial Bold.ttf'),('Arial-Italic','Arial Italic.ttf')]:pdfmetrics.registerFont(TTFont(name,'/System/Library/Fonts/Supplemental/'+fn))
pdfmetrics.registerFontFamily('Arial',normal='Arial',bold='Arial-Bold',italic='Arial-Italic',boldItalic='Arial-Bold')
W=A4[0]-104
ss={'body':ParagraphStyle('body',fontName='Arial',fontSize=10.2,leading=14.5,spaceAfter=9),'title':ParagraphStyle('title',fontName='Arial-Bold',fontSize=21,leading=26,textColor=colors.HexColor('#214356'),spaceAfter=17),'h2':ParagraphStyle('h2',fontName='Arial-Bold',fontSize=15,leading=20,spaceBefore=15,spaceAfter=9,keepWithNext=True,textColor=colors.HexColor('#214356')),'h3':ParagraphStyle('h3',fontName='Arial-Bold',fontSize=11.5,leading=16,spaceBefore=10,spaceAfter=7,keepWithNext=True),'cap':ParagraphStyle('cap',fontName='Arial',fontSize=9,leading=12.3,spaceAfter=10),'note':ParagraphStyle('note',fontName='Arial',fontSize=8.5,leading=11.5,spaceAfter=8),'cell':ParagraphStyle('cell',fontName='Arial',fontSize=10,leading=14.5,spaceAfter=11),'code':ParagraphStyle('code',fontName='Courier',fontSize=8,leading=11)}
def clean(s):return s.replace('\u2013','-').replace('\u2014','-').replace('\u2011','-').replace('\u00ad','')
def p(s,k='body'):return Paragraph(html.escape(clean(s)),ss[k])
def crop(n,box,name):
 im=PI.open(base/f'original-{n}.png').crop(box);dest=base/(name+'.png');im.save(dest);return dest
f1a=crop(1,(64,434,309,585),'figure-1a');f1b=crop(1,(64,756,309,928),'figure-1b')
f2=[crop(2,b,f'figure-2{j}') for j,b in enumerate([(64,219,310,410),(64,447,310,599),(64,637,310,835)])]
f3=crop(3,(50,218,327,1034),'figure-3');f4=crop(4,(51,218,330,1034),'figure-4')
def img(path,width):
 im=PI.open(path);return Image(str(path),width=width,height=width*im.height/im.width)
def fig1():
 captions=['Figura 1a. Prototipo 1: AR Windows mostra i sottotitoli in una finestra del browser di HoloLens. Le finestre possono essere collocate nello spazio tridimensionale vicino agli interlocutori o ai materiali visivi, come le diapositive.','Figura 1b. Prototipo 2: AR Subtitles mostra una finestra di sottotitoli a distanza fissa davanti all’utente, che si muove con la sua testa.']
 cells=[]
 for j,f in enumerate([f1a,f1b]):cells.append([img(f,220),Spacer(1,6),p(captions[j],'cap')])
 t=Table([cells],colWidths=[W/2,W/2]);t.setStyle(TableStyle([('VALIGN',(0,0),(-1,-1),'TOP'),('LEFTPADDING',(0,0),(-1,-1),0),('RIGHTPADDING',(0,0),(-1,-1),12)]));return KeepTogether([Spacer(1,8),t,Spacer(1,7)])
def fig2():
 cells=[]
 for j,f in enumerate(f2):cells.append([img(f,150),p('('+chr(97+j)+')','cap')])
 t=Table([cells],colWidths=[W/3]*3);t.setStyle(TableStyle([('VALIGN',(0,0),(-1,-1),'TOP'),('LEFTPADDING',(0,0),(-1,-1),0)]))
 return KeepTogether([Spacer(1,8),t,p('Figura 2. (a) Incontro individuale con AR Subtitles; (b) riunione di gruppo con AR Windows; (c) il primo autore posiziona una finestra di sottotitoli vicino a un interlocutore usando AR Windows.','cap')])
text3=[('Posizionamento dei sottotitoli','Come sono collocati nello spazio tridimensionale? Si spostano automaticamente, per esempio per seguire chi parla?'),('Lunghezza e dimensioni','Quante parole e righe vengono mostrate? Con quali dimensioni?'),('Fedeltà della trascrizione','Le parole sono trascritte integralmente oppure si usa una sintesi, per esempio un riassunto per argomenti o soltanto i sostantivi?'),('Voce di chi indossa il visore','Viene trascritta? Se sì, come viene rappresentata visivamente?'),('Informazioni contestuali','Quali informazioni sull’interlocutore sono fornite, per esempio nome, tono e volume della voce?'),('Informazioni non verbali','Quali suoni non appartenenti al parlato sono importanti e come vanno rappresentati, per esempio un cane che abbaia o una porta che si apre?'),('Gestione degli errori','Come vengono rappresentati ed eventualmente corretti gli errori di trascrizione?')]
text4=[('Visibilità delle informazioni','Quanto sono visibili i sottotitoli? Per esempio: visualizzazione privata, riservata all’utente DHH, oppure pubblica, su un grande schermo proiettato in aula.'),('Dimensione del gruppo','Quante persone partecipano? Per esempio: incontro individuale, gruppo medio attorno a un tavolo o gruppo più ampio durante una lezione.'),('Attività fisica','Quale attività svolgono gli interlocutori? Sono tutti seduti? Chi parla cammina e gli altri sono seduti, come durante una lezione? Oppure tutti si muovono, per esempio camminando?'),('Sensibilità degli argomenti e interazione','Come cambiano le esigenze in funzione dell’argomento? Per esempio: informazioni riservate, come quelle finanziarie, o contenuti emotivamente intensi, come nelle conversazioni intime.'),('Durata prevista dell’interazione','Qual è la durata prevista della conversazione?'),('Relazione con gli interlocutori','Come cambiano le esigenze in base al rapporto e al grado di familiarità con le altre persone?')]
def designfigure(n):
 story.append(PageBreak());story.append(p(f'Figura {n} - '+('Progettazione dell’interfaccia' if n==3 else 'Contesti d’uso'),'h2'))
 story.append(p('Riquadro originale e traduzione italiana integrale dei contenuti.','note'))
 right=[]
 for title,body in (text3 if n==3 else text4):
  right.append(Paragraph('<b>'+html.escape(title)+'.</b> '+html.escape(body),ss['cell']))
 table=Table([[img(f3 if n==3 else f4,175),right]],colWidths=[195,W-195]);table.setStyle(TableStyle([('VALIGN',(0,0),(-1,-1),'TOP'),('LEFTPADDING',(0,0),(-1,-1),0),('RIGHTPADDING',(0,0),(-1,-1),8)]))
 story.append(table);story.append(Spacer(1,8));story.append(p(f'Figura {n}. '+('Considerazioni sulla progettazione dell’interfaccia per la sottotitolazione in realtà aumentata su HMD.' if n==3 else 'Considerazioni sui contesti d’uso della sottotitolazione in realtà aumentata su HMD.'),'cap'))
story=[]
for line in (base/'traduzione.txt').read_text().splitlines():
 line=line.strip()
 if not line:continue
 if line=='!FIG1A':story.append(fig1())
 elif line=='!FIG1B':continue
 elif line=='!FIG2':story.append(fig2())
 elif line=='!FIG3':designfigure(3)
 elif line=='!FIG4':designfigure(4);story.append(PageBreak())
 elif line.startswith('### '):story.append(p(line[4:],'h3'))
 elif line.startswith('## '):story.append(p(line[3:],'h2'))
 elif line.startswith('# '):story.append(p(line[2:],'title'))
 else:
  k='note' if line.startswith(('Traduzione italiana','Avviso sui diritti')) else 'body'
  story.append(p(line.replace('uno studente universitario di secondo livello o post-laurea','uno studente di corsi post-laurea'),k))
story.append(PageBreak());story.append(p('Riferimenti bibliografici dell’originale','h2'));story.append(p('Numerazione e lingua dei titoli conservate.','note'))
s=(base/'source.txt').read_text().split('=== PAGE 5 ===')[1].split('References',1)[1]
refs=re.split(r'(?m)^\s*(\d{1,2})\.\s+',s)
for j in range(1,len(refs),2):story.append(p(refs[j]+'. '+re.sub(r'\s+',' ',refs[j+1]).strip(),'note'))
story.append(Spacer(1,10));story.append(p('Voce BibTeX essenziale del paper tradotto','h3'))
bib='''@inproceedings{jain2018_ar_autoethnographic,
  author = {Jain, Dhruv and Chinh, Bonnie and Findlater, Leah
            and Kushalnagar, Raja and Froehlich, Jon},
  title = {Exploring Augmented Reality Approaches to Real-Time
           Captioning: A Preliminary Autoethnographic Study},
  booktitle = {DIS '18 Companion},
  year = {2018},
  doi = {10.1145/3197391.3205404}
}'''
story.append(Preformatted(bib,ss['code']))
def footer(c,d):
 c.setStrokeColor(colors.HexColor('#ccd6dc'));c.line(52,43,A4[0]-52,43);c.setFont('Arial',8);c.setFillColor(colors.HexColor('#53626b'));c.drawString(52,29,'Jain et al. - DIS 2018 | Traduzione italiana non ufficiale');c.drawRightString(A4[0]-52,29,str(d.page))
 if d.page>1:c.drawString(52,A4[1]-30,'Realtà aumentata e sottotitolazione: studio autoetnografico preliminare')
doc=SimpleDocTemplate(str(out),pagesize=A4,leftMargin=52,rightMargin=52,topMargin=52,bottomMargin=58,title='Approcci AR alla sottotitolazione - Traduzione italiana',author='Traduzione non ufficiale del paper di Jain et al. (2018)')
doc.build(story,onFirstPage=footer,onLaterPages=footer)
r=PdfReader(out);print(out);print('Pagine:',len(r.pages));print('Parole:',sum(len(pg.extract_text().split()) for pg in r.pages))
