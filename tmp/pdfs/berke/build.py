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
base=Path('/Users/alessandrofeliziani/development/ecoeye_server');work=base/'tmp/pdfs/berke'
source=Path('/Users/alessandrofeliziani/Downloads/3132525.3132541.pdf')
# Coordinate in pixel sulle pagine originali renderizzate a 1800 pixel di altezza.
crops=[('fig1',2,(150,895,645,1176)),('fig3',3,(709,410,1270,1580)),('fig4',4,(805,1270,1270,1600)),('fig5',5,(150,1355,640,1580)),('fig6',6,(175,121,615,466)),('fig7',6,(175,755,615,1070)),('fig8',6,(127,1240,672,1590)),('fig9',6,(723,394,1277,749))]
for name,page,box in crops:
 im=PILImage.open(work/f'originale-{page:02}.png');im.crop(box).save(work/f'{name}.png')
for n,f in [('Body','Arial.ttf'),('BodyBold','Arial Bold.ttf'),('BodyItalic','Arial Italic.ttf')]:pdfmetrics.registerFont(TTFont(n,'/System/Library/Fonts/Supplemental/'+f))
pdfmetrics.registerFontFamily('Body',normal='Body',bold='BodyBold',italic='BodyItalic',boldItalic='BodyBold')
styles=getSampleStyleSheet()
for name,font,size,leading,space in [('BodyIT','Body',10.1,14,7),('NoteIT','Body',8.4,11.4,9),('AuthorIT','Body',10.4,14,6),('TitleIT','BodyBold',20,24,14),('H2IT','BodyBold',14,18,8),('H3IT','BodyBold',11.7,15,7),('H4IT','BodyBold',10.5,14,6),('QuoteIT','BodyItalic',9.7,13.5,9),('BibIT','Body',8.5,11.5,6),('CellIT','Body',8.6,11.5,0)]:
 styles.add(ParagraphStyle(name=name,fontName=font,fontSize=size,leading=leading,spaceAfter=space,spaceBefore=10 if name.startswith('H') else 0,keepWithNext=name.startswith('H'),textColor=colors.HexColor('#183a4c') if name.startswith('H') or name=='TitleIT' else colors.HexColor('#20282d')))
styles['QuoteIT'].leftIndent=15; styles['QuoteIT'].rightIndent=12;styles['NoteIT'].textColor=colors.HexColor('#52616a')
def para(s,style='BodyIT'):return Paragraph(escape(s),styles[style])
def table(rows,widths):
 t=Table([[para(str(c),'CellIT') for c in row] for row in rows],colWidths=widths,repeatRows=1,hAlign='LEFT')
 t.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#e6eef2')),('VALIGN',(0,0),(-1,-1),'TOP'),('GRID',(0,0),(-1,-1),.35,colors.HexColor('#a6b8c2')),('LEFTPADDING',(0,0),(-1,-1),6),('RIGHTPADDING',(0,0),(-1,-1),6),('TOPPADDING',(0,0),(-1,-1),5),('BOTTOMPADDING',(0,0),(-1,-1),5)]));return t
width=A4[0]-98
r1=[['Modifica per comunicare la confidenza','Ricerca precedente'],['Variazione del carattere','Piquard-Kipffer et al. [34]'],['Colore del carattere','Shiver e Wolfe [39]'],['Sottolineatura','Vertanen e Kristensson [42]']]
r2=[['Modifica per altre ragioni','Ricerca precedente'],['Bordi colorati','Vy [43]'],['Posizionamento dinamico','Hong et al. [18]'],['Dimensione dinamica','Wang et al. [45]'],['Emoji','Lee et al. [28]'],['Rimozione di testo','Ferdiansyah e Nakagawa [12]'],['Sillabe','Secară [38]'],['Spaziatura del testo','Nambo et al. [32]'],['Visualizzazione con tracciamento','Kushalnagar et al. [25]'],['Trasparenza','Miller et al. [30]']]
r3=[['Etichetta','Descrizione italiana'],['no_change','Condizione di riferimento: nessuna marcatura'],['bold_c','Grassetto sulle parole ad alta confidenza'],['bold_u','Grassetto sulle parole incerte'],['color_c','Verde sulle parole ad alta confidenza'],['color_u','Rosso sulle parole incerte'],['size_u','Carattere più piccolo sulle parole incerte'],['r_gray','Livelli di grigio in funzione della confidenza'],['r_size','Dimensione del carattere in funzione della confidenza'],['del_u','Parole incerte sostituite da una sottolineatura vuota'],['it_u','Corsivo sulle parole incerte'],['ul_u','Sottolineatura delle parole incerte'],['ul_gray_u','Sottolineatura e grigio sulle parole incerte']]
story=[];lines=(work/'traduzione.txt').read_text().splitlines();i=0
while i<len(lines):
 line=lines[i];i+=1
 if not line.strip():continue
 if re.fullmatch(r'\[FIG\d+\]',line):
  name=line[1:-1].lower();im=Image(str(work/f'{name}.png'));w=270 if name=='fig3' else min(width,365);h=im.imageHeight*w/im.imageWidth
  if h>550:w*=550/h;h=550
  im.drawWidth=w;im.drawHeight=h;im.hAlign='CENTER'
  group=[Spacer(1,6),im,Spacer(1,7)]
  if i<len(lines) and lines[i].startswith('DIDASCALIA|'):group.append(para(lines[i].split('|',1)[1],'NoteIT'));i+=1
  story.append(KeepTogether(group));continue
 if line=='[FIG2TABLE]':story.extend([table(r1,[width*.52,width*.48]),Spacer(1,8),table(r2,[width*.52,width*.48])]);continue
 if line=='[STYLES]':story.append(table(r3,[90,width-90]));continue
 if line=='[BIB]':
  reader=PdfReader(source);text='\n'.join(p.extract_text() for p in reader.pages[8:]);text=text[text.index('8. REFERENCES'):]
  text=re.sub(r'\[\s*(\d+)\s*\]',lambda m:'['+m[1]+']',text)
  text=re.sub(r'Session: Sign Language & Captioning\s*ASSETS.*?USA\s*16[34]','',text,flags=re.S)
  # Rimuove soltanto l'intestazione/piede noto prima delle voci successive.
  if '[17]' not in text:
   text='\n'.join(p.extract_text() for p in reader.pages[8:]);text=text[text.index('8. REFERENCES'):];text=re.sub(r'\[\s*(\d+)\s*\]',lambda m:'['+m[1]+']',text)
   text=re.sub(r'Session: Sign Language & Captioning\s*ASSETS[^\n]*\n16[34]','',text)
  text=text[text.index('[1]'):]
  refs=re.split(r'\n(?=\[\d+\])',text)
  for ref in refs:
   ref=re.sub(r'-\s*\n(?=[a-z])','',ref);ref=re.sub(r'\s+',' ',ref).strip();ref=re.sub(r'Session: Sign Language & Captioning.*$','',ref).strip();story.append(para(ref,'BibIT'))
  assert len(refs)==47,len(refs)
  continue
 sty='BodyIT'
 for prefix,s in [('#### ','H4IT'),('### ','H3IT'),('## ','H2IT'),('# ','TitleIT'),('AUTORI|','AuthorIT'),('FONTE|','NoteIT'),('NOTA|','NoteIT'),('DIDASCALIA|','NoteIT'),('CIT|','QuoteIT')]:
  if line.startswith(prefix):line=line[len(prefix):];sty=s;break
 if line in ['8. Riferimenti bibliografici','Avvertenza sui diritti riportata nell’originale']:story.append(PageBreak())
 story.append(para(line,sty))
def footer(c,d):
 c.setStrokeColor(colors.HexColor('#d9e1e5'));c.line(49,42,A4[0]-49,42);c.setFont('Body',7.6);c.setFillColor(colors.HexColor('#52616a'));c.drawString(49,29,'Berke, Caulfield e Huenerfauth (2017) | Traduzione italiana non ufficiale');c.drawRightString(A4[0]-49,29,str(d.page))
out=base/'output/pdf/Berke_Caulfield_Huenerfauth_2017_traduzione_italiana.pdf'
SimpleDocTemplate(str(out),pagesize=A4,leftMargin=49,rightMargin=49,topMargin=44,bottomMargin=57,title='Persone sorde e ipoacusiche e sottotitolazione ASR imperfetta negli incontri individuali',author='Larwan Berke, Christopher Caulfield, Matt Huenerfauth; traduzione non ufficiale').build(story,onFirstPage=footer,onLaterPages=footer)
r=PdfReader(out);print(out);print('Pagine',len(r.pages))
for i,p in enumerate(r.pages):print(i+1,len(p.extract_text()),p.extract_text()[:85].replace('\n',' '))
