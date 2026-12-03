from pathlib import Path
from xml.sax.saxutils import escape
import re
from PIL import Image as PILImage
from pypdf import PdfReader
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Image, Table, TableStyle, KeepTogether, PageBreak
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib import colors
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.pagesizes import A4
base=Path('/Users/alessandrofeliziani/development/ecoeye_server');work=base/'tmp/pdfs/kafle'
source=Path('/Users/alessandrofeliziani/Library/CloudStorage/OneDrive-UniversitàPolitecnicadelleMarche/Laurea/Tesi/Utili/Risorse/Studio scrittura tesi/Effect of Speech Recognition Errors on Text Understandability for People who are Deaf or Hard of Hearing.pdf')
# Ritagli delle formule e dei grafici, senza ridisegnare i dati.
for name,page,box in [('eq1',2,(140,1220,615,1290)),('eq2',2,(210,1470,615,1521)),('eq3',5,(730,545,1165,610)),('fig1',4,(665,1060,1150,1319)),('fig2',5,(120,700,610,1060))]:
 im=PILImage.open(work/f'originale-{page}.png');im.crop(box).save(work/f'{name}.png')
for n,f in [('Body','Arial.ttf'),('BodyBold','Arial Bold.ttf'),('BodyItalic','Arial Italic.ttf')]:pdfmetrics.registerFont(TTFont(n,'/System/Library/Fonts/Supplemental/'+f))
pdfmetrics.registerFontFamily('Body',normal='Body',bold='BodyBold',italic='BodyItalic',boldItalic='BodyBold')
styles=getSampleStyleSheet()
for name,font,size,leading,space in [('BodyIT','Body',10.1,14,7),('NoteIT','Body',8.4,11.4,9),('AuthorIT','Body',10.4,14,6),('TitleIT','BodyBold',20,24,14),('H2IT','BodyBold',14,18,8),('H3IT','BodyBold',11.7,15,7),('H4IT','BodyBold',10.5,14,6),('ExampleIT','Body',9.1,12.5,7),('BibIT','Body',8.6,11.6,6),('CellIT','Body',8.1,10.7,0)]:
 styles.add(ParagraphStyle(name=name,fontName=font,fontSize=size,leading=leading,spaceAfter=space,spaceBefore=10 if name.startswith('H') else 0,keepWithNext=name.startswith('H'),textColor=colors.HexColor('#183a4c') if name.startswith('H') or name=='TitleIT' else colors.HexColor('#20282d')))
styles['ExampleIT'].leftIndent=12; styles['ExampleIT'].rightIndent=8
styles['NoteIT'].textColor=colors.HexColor('#52616a')
def para(s,style='BodyIT'):
 s=escape(s).replace('&lt;b&gt;','<b>').replace('&lt;/b&gt;','</b>')
 return Paragraph(s,styles[style])
def table(rows,widths):
 t=Table([[para(str(c),'CellIT') for c in row] for row in rows],colWidths=widths,repeatRows=1,hAlign='LEFT')
 t.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#e6eef2')),('VALIGN',(0,0),(-1,-1),'TOP'),('GRID',(0,0),(-1,-1),.35,colors.HexColor('#a6b8c2')),('LEFTPADDING',(0,0),(-1,-1),6),('RIGHTPADDING',(0,0),(-1,-1),6),('TOPPADDING',(0,0),(-1,-1),6),('BOTTOMPADDING',(0,0),(-1,-1),6)]));return t
width=A4[0]-98
rows1=[['','Trascrizione (stimolo originale)','Perdita WER','Perdita media di comprensibilità'],['Riferimento','The meeting today has been cancelled and is scheduled for next Thursday.','N/D','N/D'],['Ipotesi ASR 1','The meet in today has been cancelled an is scheduled for next Thursday.','25%','8,425%'],['Ipotesi ASR 2','The meeting today has been capital and is skidoo for next Thursday.','16,67%','46,425%']]
rows2=[['Caratteristica','Descrizione','Tipo'],['1. WordLength','Lunghezza media delle parole nella regione.','Numerica'],['2. SaliencyIndex','Punteggio TF-IDF medio delle parole nella regione, che ne rappresenta l’importanza.','Numerica'],['3. POSTag','Categoria grammaticale assegnata alla regione secondo l’ordine di priorità descritto nella sezione 3.2.2.','Categorica'],['4. SyllableLength','Numero medio di sillabe delle parole nella regione.','Numerica'],['5. SentimentOrientation','Indica se la regione altera il sentiment originale delle parole di riferimento, in generale positivo o negativo.','Categorica'],['6. ContentOrFunction','Indica se la regione contiene una parola di contenuto.','Categorica']]
rows3=[['Modello','AUC','Soglia','Accura-tezza','F-measure','Precisione','Richiamo','Accuratezza bilanciata'],['Logit (Ml)','0,496','0,539','0,618','0,754','0,618','0,968','0,498'],['Random forest (Mrf)','0,572','0,444','0,620','0,744','0,631','0,844','0,533'],['SVM (Ms)','0,496','0,605','0,617','0,738','0,625','0,919','0,497']]
story=[]
for line in (work/'traduzione.txt').read_text().splitlines():
 if not line.strip():continue
 if line.startswith('[EQ') or line.startswith('[FIG'):
  name=line[1:-1].lower();im=Image(str(work/f'{name}.png'));w=min(width,360 if name.startswith('fig') else 355);im.drawHeight=im.imageHeight*w/im.imageWidth;im.drawWidth=w;im.hAlign='CENTER';story.extend([Spacer(1,6),im,Spacer(1,7)]);continue
 if line=='[TAB1]':story.append(table(rows1,[75,242,65,width-382]));continue
 if line=='[TAB2]':story.append(table(rows2,[123,width-193,70]));continue
 if line=='[TAB3]':story.append(table(rows3,[91,43,43,56,60,60,52,width-405]));continue
 if line=='[BIB]':
  text=PdfReader(source).pages[5].extract_text();text=text[text.index('[1]'):];refs=re.split(r'\n(?=\[\d+\])',text)
  for ref in refs:
   ref=re.sub(r'-\n(?=[a-z])','',ref);ref=re.sub(r'\s+',' ',ref).strip();ref=re.sub(r' 25$','',ref);story.append(para(ref,'BibIT'))
  continue
 sty='BodyIT'
 for prefix,s in [('#### ','H4IT'),('### ','H3IT'),('## ','H2IT'),('# ','TitleIT'),('AUTORI|','AuthorIT'),('FONTE|','NoteIT'),('NOTA|','NoteIT'),('DIDASCALIA|','NoteIT'),('ESEMPIO|','ExampleIT'),('TRADUZIONE|','ExampleIT'),('BRANO|','ExampleIT')]:
  if line.startswith(prefix):line=line[len(prefix):];sty=s;break
 if line=='7. Riferimenti bibliografici':story.append(PageBreak())
 story.append(para(line,sty))
def footer(c,d):
 c.setStrokeColor(colors.HexColor('#d9e1e5'));c.line(49,42,A4[0]-49,42);c.setFont('Body',7.6);c.setFillColor(colors.HexColor('#52616a'));c.drawString(49,29,'Kafle e Huenerfauth (2016) | Traduzione italiana non ufficiale');c.drawRightString(A4[0]-49,29,str(d.page))
out=base/'output/pdf/Kafle_Huenerfauth_2016_traduzione_italiana.pdf'
SimpleDocTemplate(str(out),pagesize=A4,leftMargin=49,rightMargin=49,topMargin=44,bottomMargin=57,title='Effetto degli errori di riconoscimento vocale sulla comprensibilità del testo',author='Sushant Kafle e Matt Huenerfauth; traduzione italiana non ufficiale').build(story,onFirstPage=footer,onLaterPages=footer)
r=PdfReader(out);print(out);print('Pagine',len(r.pages))
for i,p in enumerate(r.pages):print(i+1,len(p.extract_text()),p.extract_text()[:90].replace('\n',' '))
