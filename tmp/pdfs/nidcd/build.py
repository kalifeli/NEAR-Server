from pathlib import Path
from xml.sax.saxutils import escape
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Image, PageBreak
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.pagesizes import A4
base=Path('/Users/alessandrofeliziani/development/ecoeye_server')
font='/System/Library/Fonts/Supplemental/Arial.ttf'
bold='/System/Library/Fonts/Supplemental/Arial Bold.ttf'
pdfmetrics.registerFont(TTFont('Body',font));pdfmetrics.registerFont(TTFont('BodyBold',bold))
styles=getSampleStyleSheet()
styles.add(ParagraphStyle(name='Article',fontName='Body',fontSize=10.3,leading=14.4,spaceAfter=8))
styles.add(ParagraphStyle(name='TitleIT',fontName='BodyBold',fontSize=21,leading=25,textColor=colors.HexColor('#17384a'),spaceAfter=16))
for name,size,lead in [('H2IT',14,18),('H3IT',11.5,15),('H4IT',10.5,14)]:
 styles.add(ParagraphStyle(name=name,fontName='BodyBold',fontSize=size,leading=lead,spaceBefore=12,spaceAfter=7,keepWithNext=True,textColor=colors.HexColor('#17384a')))
styles.add(ParagraphStyle(name='NoteIT',fontName='Body',fontSize=8.6,leading=12,spaceAfter=10,textColor=colors.HexColor('#45545a')))
styles.add(ParagraphStyle(name='BulletIT',parent=styles['Article'],leftIndent=12,firstLineIndent=-9,spaceAfter=5))
out=base/'output/pdf/NIDCD_dispositivi_assistivi_traduzione_italiana.pdf'
story=[]
for line in (base/'tmp/pdfs/nidcd/traduzione.txt').read_text().splitlines():
 if not line.strip():continue
 if line == '## Dove posso trovare ulteriori informazioni?': story.append(PageBreak())
 if line=='[IMMAGINE]':
  im=Image(str(base/'tmp/pdfs/nidcd/X28.jpg')); ratio=75/im.imageHeight;im.drawHeight=75;im.drawWidth=im.imageWidth*ratio;im.hAlign='LEFT'; story.extend([Spacer(1,5),im,Spacer(1,5)]);continue
 sty='Article'
 for prefix,s in [('#### ','H4IT'),('### ','H3IT'),('## ','H2IT'),('# ','TitleIT'),('NOTA EDITORIALE|','NoteIT'),('DIDASCALIA|','NoteIT')]:
  if line.startswith(prefix):line=line[len(prefix):];sty=s;break
 if line.startswith('• '):sty='BulletIT'
 text=escape(line)
 if line.startswith('https://'):text='<link href="'+line+'" color="#245873">Fonte online NIDCD</link>'
 story.append(Paragraph(text,styles[sty]))
def page(c,d):
 c.setStrokeColor(colors.HexColor('#dce3e6'));c.line(48,43,A4[0]-48,43)
 c.setFont('Body',8);c.setFillColor(colors.HexColor('#59666d'));c.drawString(48,30,'NIDCD | Traduzione italiana non ufficiale');c.drawRightString(A4[0]-48,30,str(d.page))
doc=SimpleDocTemplate(str(out),pagesize=A4,rightMargin=49,leftMargin=49,topMargin=44,bottomMargin=57,title='Dispositivi assistivi - Traduzione italiana del documento NIDCD',author='Traduzione italiana non ufficiale da NIDCD')
doc.build(story,onFirstPage=page,onLaterPages=page)
from pypdf import PdfReader
r=PdfReader(out);print('PDF:',out,'Pagine:',len(r.pages))
for i,p in enumerate(r.pages):print(i+1,len(p.extract_text()),p.extract_text()[:70].replace('\n',' '))
