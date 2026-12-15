;============================================================================
;  eskd_font.il - the ESKD stroke font (GOST 2.304 type B) as a library:
;  the glyph programs, their measured metrics, the pen interpreter, and text
;  layout - straight or on a circle, with a minimum copper gap between letters,
;  tracking, justification and an exact-height mode.
;  Part of the ktl library (skill/lib); load it through ktl_all.il.
;
;  The glyph table and the pen interpreter come from Alexander Akulin's addeskd.il
;  (Copyright (C) 2012-2020 PCB SOFT, "License: Free use and free modification. No
;  support."); Akulin's earlier Rus_String.il (2012, PCB technology) has them too. They
;  keep that licence. The metrics and the layout were added in 2026 by Karlson_RWA and
;  Claude (Anthropic AI assistant) and are under the MIT licence
;  (SPDX-License-Identifier: MIT; the text is the LICENSE file of the repository).
;  Moved out of addeskd.il 3.1 in ktl 1.0.
;  One glyph differs from Akulin's addeskd.il (1.4) and from addeskd 2.x-4.2: the LOW
;  LINE "_" is 22 units long, not 44 - the owner's own edit in a copy of Akulin's
;  Rus_String.il ("make the underscore a little shorter"), taken in ktl 1.3.
;
;  PURE GEOMETRY: every function returns axlPath structures or numbers; nothing
;  is written to the design, no global is read or set. The tools draw the paths.
;
;  Font units: the nominal height of the text is 40 units (ESKD_FontUnits). Caps
;  span 2..38 of them, i.e. 0.9 of the height, and the 2 units left top and bottom
;  are half the GOST pen (h/10) - with pen = h/10 the copper is exactly h tall.
;
;  A STYLE is a disembodied property list made by eskdStyle:
;     size      nominal text height, design units
;     width     pen width of the paths a call returns
;     pen       the widest pen of all copies drawn together - the spacing uses it,
;               so copies on two layers with different widths still line up
;     rotate    degrees;  mirror  t/nil
;     just      "Left" | "Center" | "Right"
;               straight: the placement point is the start / middle / end of the
;               text's advance; on a circle: the first glyph's middle / the middle
;               of the whole text / the last glyph's middle is on the axis through
;               the centre (Left is what ESKD 2.6..3.1 always did)
;     tracking  extra advance after every glyph but the last, design units
;     exact     t: shrink the skeleton so that the cap COPPER height equals size:
;               0.9*h_eff + exactPen = size (exactPen defaults to width)
;     gapOn gap keep at least 'gap' of copper between neighbouring glyphs
;     radial radius arcdir   text on a circle of 'radius' around the placement
;               point; arcdir 1 = inward (tops to the centre), -1 = outward
;
;  Public functions:
;     eskdStyle eskdLayout eskdStringPaths eskdGlyphPaths eskdHeightEffective
;     eskdGlyphProgram eskdGlyphMetrics eskdSupported eskdUnsupported eskdCodes
;     eskdTightestGap (ktl 1.4)
;  Tests: tests/skill/test_font.il, test_layout.il; the geometry of 3.1 is kept
;  byte for byte by tests/golden (tests/skill/test_baseline.il).
;============================================================================

ESKD_FontUnits = 40.0
ESKD_FontBase  = 2.0		; the ink of a normal glyph starts 2 units above its origin
ESKD_CapShare  = 0.9		; caps span 36 of the 40 units

procedure( eskdStyle( @key (size 3.0) (width 0.2) (pen nil) (rotate 0.0) (mirror nil)
						   (just "Left") (tracking 0.0) (exact nil) (exactPen nil)
						   (gapOn nil) (gap 0.15) (radial nil) (radius 0.0) (arcdir 1))
	list( nil 'size size 'width width 'pen (pen || width) 'rotate rotate 'mirror mirror
		'just just 'tracking (tracking || 0.0) 'exact exact 'exactPen (exactPen || width)
		'gapOn gapOn 'gap (gap || 0.0) 'radial radial 'radius (radius || 0.0) 'arcdir arcdir)
)

; The skeleton height: the nominal size, or - in exact mode - the size whose caps,
; plus the pen, are exactly 'size' tall. nil when that is impossible (pen >= size).
procedure( eskdHeightEffective( style)
	let( (h)
		if( style->exact
		then
			h = (style->size - style->exactPen) / ESKD_CapShare
			if( h > 0.0 h nil)
		else style->size
		)
	)
)

; The character codes of a string: cp1251 bytes, one per character.
procedure( eskdCodes( text)
	foreach( mapcar c parseString( text "") charToInt( stringToSymbol( c)))
)

procedure( eskdSupported( code)
	eskdGlyphProgram( code) && t
)

; The characters of 'text' the font cannot draw, each once, in order of appearance.
; They would be left out of the text with no advance - the caller says so.
procedure( eskdUnsupported( text)
	let( (bad)
		bad = nil
		foreach( c parseString( text "")
			unless( eskdSupported( charToInt( stringToSymbol( c))) || member( c bad)
				bad = cons( c bad)
			)
		)
		reverse( bad)
	)
)


;============================================================================ the pen
; --- stroke stitching helpers -------------------------------------------------
; Extend an already-open path instead of starting a new DB path per segment,
; so a continuous pen-down run becomes ONE connected line/arc element.
; 'cur' is the open path (nil = none yet); returns the (possibly new) open path.
procedure( _eskdPathLine( cur txy1 txy2 width )
	unless( cur  cur = axlPathStart( list( txy1 ) ) )
	axlPathLine( cur width txy2 )
	cur
)
procedure( _eskdPathArc( cur txy1 txy2 width cw big r )
	unless( cur  cur = axlPathStart( list( txy1 ) ) )
	axlPathArcRadius( cur width txy2 cw big r )
	cur
)

; The pen interpreter. code: the glyph; text_XY0: its origin (absolute); size: the
; skeleton height; rot: degrees; mirror; width: the path width; scale_coef: the SHP
; scale divisor (1.0 at the top level, sub-shapes inherit it). Returns (paths endPoint).
procedure( _eskdGlyph( code text_XY0 size rot mirror width scale_coef)
    let( (char_graphics TXY1 TXY2 Xscale Yscale path_list Char_Data
          (font_upper 40) (stage 0)
	    (X1 0.0) (X2 0.0) (Y1 0.0) (Y2 0.0) 		; local XY of line segment
	    (cmd_pen 1)
		(stack_X nil)  (stack_Y nil) (cur_path nil)
 	    line_path clock_wise (Arc_H 0.0) (Arc_L 0.0) ( Arc_R 0.0) (Move_Value 0.0) (Move_Dir 0)
	    (Arc_OctStart 0.0) ( Arc_OctNum 0.0) ( Arc_CenterX 0.0) ( Arc_CenterY 0.0) Arc_BIG  (Arc_Finish 0.0)
	    (Shift_Start 0.0) (Shift_End 0.0) )	; local variables - Move_Dir and Shift_* leaked as globals up to 3.1

	Xscale = size/float(font_upper)
	Yscale = Xscale		; should depend on text block width parameter
	path_list = nil		; will contain the whole graphics of character

      ; take the graphical description of character from the library
      char_graphics = eskdGlyphProgram( code)
      if( char_graphics
	foreach( graph_cmd  char_graphics
	  caseq( stage
	  (0 				; read the command
	    if( graph_cmd <=15
	    then
	      caseq( graph_cmd
		(1
			cmd_pen=1	; pen down
		)
		(2
			cmd_pen=2	; pen up
			when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )	; flush stitched stroke
		)
		(3   
			stage=3	; scale coef to divide by
		)
		(4   
			stage=4	; scale coef to multiply by 
		)
		(5   
			stack_X = cons( X1, stack_X)		;save current XY in stack
			stack_Y = cons( Y1, stack_Y)
			stage=0
		)
		(6   
			when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )	; flush before position jump
			X1 = car( stack_X)		; restore current XY from stack
			Y1 = car( stack_Y)
			stack_X = cdr( stack_X)
			stack_Y = cdr( stack_Y)
			stage=0
		)
		(7   
			stage=7	; use another character shape - 7 CharCode
		)
		(8   
			stage=8	; move with dX dY
		)
		(9   
			stage=9	; sequence of moves with dX dY, ..., 0,0
		)
		(10
			stage=10	; arc R 0xSN
		)
		(11
			stage=11	; arc 
		)
		(12
			stage=12	; arc with dX dY h
		)
		(13   
			stage=13	; sequence of arcs with dX dY h, ..., 0,0
		)
		)	; graph_cmd
	    else
		Move_Dir = graph_cmd & 0x0F
		Move_Value = (graph_cmd & 0xF0)/16 / scale_coef
		caseq( Move_Dir
		( (0 2 14)
			X2 = X1+Move_Value
		)
		( (6 8 10)
			X2 = X1-Move_Value
		))
		caseq( Move_Dir
		( (2 4 6)
			Y2 = Y1+Move_Value
		)
		( (10 12 14)
			Y2 = Y1-Move_Value
		))

		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)
		
		when( cmd_pen==1
			cur_path = _eskdPathLine( cur_path, TXY1, TXY2, width )
		)
		X1 = X2
		Y1 = Y2
	    )		; graph_cmd > 15
	  )		; (0
	  (3
		scale_coef = scale_coef*graph_cmd
		stage=0
	  )
	  (4
		scale_coef = scale_coef/graph_cmd
		stage=0
	  )
	  (7 					; char code of sub-shape
		text_XY0 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )	; flush before sub-shape
		Char_Data = _eskdGlyph( graph_cmd, text_XY0, size, rot, mirror, width, scale_coef)
		foreach( line_path,  car(Char_Data)
			path_list = cons( line_path, path_list)
		)
		text_XY0  =  cadr(Char_Data)
		stage=0
		X1 = 0
		Y1 = 0
	  )
	  (8 					; dX parameter of dX dY
		X2 = X1+graph_cmd/scale_coef 
		stage=81	
	  )
	  (81					; dY parameter of dX dY
		Y2 = Y1+graph_cmd/scale_coef 
		stage=0	
		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)

		; draw the lines according to the entered string characters
		when( cmd_pen==1
			cur_path = _eskdPathLine( cur_path, TXY1, TXY2, width )
		)
		X1 = X2
		Y1 = Y2
	  )
	  (9					; move dX of dX dY
		X2 = X1+graph_cmd/scale_coef 
		stage=91	
	  )
	  (91					; move dY of dX dY
		Y2 = Y1+graph_cmd/scale_coef 
		if( (X1==X2 && Y1==Y2)
		  then
		stage=0		; 0,0 - end of arc sequence
		  else
		stage=9		; sequence not finished
		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)

		when( cmd_pen==1
			cur_path = _eskdPathLine( cur_path, TXY1, TXY2, width )
		)
		X1 = X2
		Y1 = Y2
		)	; !(X1==X2 && Y1==Y2)
	  )
; 10, радиус, код дуги  :   
; 0x ... начальный октант (0...7) ... число октантов (если 0 - окружность), минус - по часовой
	  (10					; arc R (-)0xSN	
		Arc_R = graph_cmd/scale_coef 
		stage=101
	  )
	  (101					; (-)0xSN
		stage=0
		if( graph_cmd<0
		then
			clock_wise = t			; minus - clockwise arc
			graph_cmd = abs( graph_cmd)
		else
			clock_wise = nil
		)
		Arc_OctNum = graph_cmd & 0x0F		; N
		if( Arc_OctNum == 0
		then
			Arc_OctNum = 8		; N=0 - full circle
		)
		Arc_OctStart = (graph_cmd & 0xF0)/16	; S

; axlUIWPrint(nil "Start: %n, Num: %n, Cmd: %x" Arc_OctStart Arc_OctNum graph_cmd)

		caseq( Arc_OctStart
		( 0
		  Arc_CenterX = X1-Arc_R
		  Arc_CenterY = Y1
		)
		( 1
		  Arc_CenterX = X1-0.707*Arc_R
		  Arc_CenterY = Y1-0.707*Arc_R
		)
		( 2
		  Arc_CenterX = X1
		  Arc_CenterY = Y1-Arc_R
		)
		( 3
		  Arc_CenterX = X1+0.707*Arc_R
		  Arc_CenterY = Y1-0.707*Arc_R
		)
		( 4
		  Arc_CenterX = X1+Arc_R
		  Arc_CenterY = Y1
		)
		( 5
		  Arc_CenterX = X1+0.707*Arc_R
		  Arc_CenterY = Y1+0.707*Arc_R
		)
		( 6
		  Arc_CenterX = X1
		  Arc_CenterY = Y1+Arc_R
		)
		( 7
		  Arc_CenterX = X1-0.707*Arc_R
		  Arc_CenterY = Y1+0.707*Arc_R
		)
		) ; Arc_Start

		Arc_BIG = (Arc_OctNum > 4)		; ? I'm not sure: >4 or >=4?

		if( clock_wise
		then
			Arc_OctNum = (-Arc_OctNum)	; clockwise direction is negative angle
		)
		Arc_Finish = 0x7 & (Arc_OctStart+Arc_OctNum)		; normalize the octant number by 7

		caseq( Arc_Finish
		( 0
		  X2 = Arc_CenterX+Arc_R
		  Y2 = Arc_CenterY
		)
		( 1
		  X2 = Arc_CenterX+0.707*Arc_R
		  Y2 = Arc_CenterY+0.707*Arc_R
		)
		( 2
		  X2 = Arc_CenterX
		  Y2 = Arc_CenterY+Arc_R
		)
		( 3
		  X2 = Arc_CenterX-0.707*Arc_R
		  Y2 = Arc_CenterY+0.707*Arc_R
		)
		( 4
		  X2 = Arc_CenterX-Arc_R
		  Y2 = Arc_CenterY
		)
		( 5
		  X2 = Arc_CenterX-0.707*Arc_R
		  Y2 = Arc_CenterY-0.707*Arc_R
		)
		( 6
		  X2 = Arc_CenterX
		  Y2 = Arc_CenterY-Arc_R
		)
		( 7
		  X2 = Arc_CenterX+0.707*Arc_R
		  Y2 = Arc_CenterY-0.707*Arc_R
		)
		) ; Arc_Finish

		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)

		Arc_R = Arc_R*size/font_upper 		; we suppose that Xscale == Yscale, and we draw circle, not oval
		when( cmd_pen==1
		    if( ( (Arc_OctNum == 8) || (Arc_OctNum == (-8) ) )
		    then
			  TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(Arc_CenterX)*Xscale : yCoord(text_XY0)+float(Arc_CenterY)*Yscale, text_XY0, mirror)
			  when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )
			  path_list = cons( axlPathStartCircle( (list TXY1 Arc_R), width), path_list)
		    else
			  when( mirror, clock_wise = !clock_wise)
			  cur_path = _eskdPathArc( cur_path, TXY1, TXY2, width, clock_wise, Arc_BIG, Arc_R )
		    )
		)
		X1 = X2
		Y1 = Y2
	  )
; 11, Shift of start, of end, higher digits of Radius, lower, arc code
; - shift of start is difference between start of precious octant 
; and arc start (in degreeх), div by 45 and mul by 256;
; - shift of end - the same, to last octant, crossed by arc;
; - higher digits - hundreds 
; (R=325 higher - 3, lower - 25, if R=75 higher - 0, lower - 75).
; 11,(108,0,0,18,062)
; 108 - shift of start arc angle from previous octant angle in degrees, X=Angle/45*256
; 0 - shift of arc end of last crossed octant
; 0 - hundreds in R value
; 18 - ones and tens in R value
; 062 - arc code		(6th octant, 2 octants clockwise)
	  (11					; arc Shift_Start Shift_End Rad_100 Rad_001 Arc_Code
		Shift_Start = float( graph_cmd)/256.*45./180*3.1415	; in degrees -> in Radian
		stage=111
	  )
	  (111					; Shift_End
		Shift_End = float( graph_cmd)/256.*45./180*3.1415	; in degrees -> in Radian
		stage=112
	  )
	  (112					; Rad_100 Rad_001 Arc_Code
		Arc_R = graph_cmd*100/scale_coef 
		stage=113
	  )
	  (113					; Rad_001 Arc_Code
		Arc_R = Arc_R+graph_cmd/scale_coef 
		stage=114
	  )
	  (114					; 0xSN
		stage=0
		if( graph_cmd<0
		then
			clock_wise = t			; minus - clockwise arc
			graph_cmd = abs( graph_cmd)
		else
			clock_wise = nil
		)
		Arc_OctNum = graph_cmd & 0x0F		; N
		if( Arc_OctNum == 0
		then
			Arc_OctNum = 8		; N=0 - full circle
		)
		Arc_OctStart = (graph_cmd & 0xF0)/16	; S

; axlUIWPrint(nil "Start: %n, Num: %n, Cmd: %x" Arc_OctStart Arc_OctNum graph_cmd)

; may be, if arc is clockwise, we should subtract Shift_Start 
		  Arc_CenterX = X1-Arc_R*cos(Arc_OctStart*3.1415/4+Shift_Start)
		  Arc_CenterY = Y1-Arc_R*sin(Arc_OctStart*3.1415/4+Shift_Start)

		Arc_BIG = (Arc_OctNum > 4)		; ? I'm not sure: >4 or >=4?

; axlUIWPrint(nil "Shift_Start: %f, Shift_End: %f, CX: %f CY: %f" Shift_Start Shift_End Arc_CenterX Arc_CenterY )

		if( clock_wise
		then
			Arc_OctNum = (-Arc_OctNum)	; clockwise direction is negative angle
		)
		Arc_Finish = 0x7 & (Arc_OctStart+Arc_OctNum)		; normalize the octant number by 7

; may be if arc is clockwise we need to subtract  Shift_End 
		  X2 = Arc_CenterX+Arc_R*cos(Arc_Finish*3.1415/4+Shift_End)
		  Y2 = Arc_CenterY+Arc_R*sin(Arc_Finish*3.1415/4+Shift_End)

; axlUIWPrint(nil "A: %n %n - %n %n, R:%n S:%n F:%n N:%n P:%n" X1 Y1 X2 Y2 Arc_R Arc_OctStart Arc_Finish Arc_OctNum cmd_pen)


		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)

		Arc_R = Arc_R*size/font_upper 
		if( cmd_pen==1
		  then
		    if( ( (Arc_OctNum == 8) || (Arc_OctNum == (-8) ) )
		    then
			  TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(Arc_CenterX)*Xscale : yCoord(text_XY0)+float(Arc_CenterY)*Yscale, text_XY0, mirror)
			  when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )
			  path_list = cons( axlPathStartCircle( (list TXY1 Arc_R), width), path_list)
		    else
			  when( mirror, clock_wise = !clock_wise)
			  cur_path = _eskdPathArc( cur_path, TXY1, TXY2, width, clock_wise, Arc_BIG, Arc_R )
		    )
		)
		X1 = X2
		Y1 = Y2

	  )
	  (12					; arc dX of dX dY h
		X2 = X1+graph_cmd/scale_coef 
		stage=121
	  )
	  (121				; arc dY of dX dY h
		Y2 = Y1+graph_cmd/scale_coef 
		stage=122
	  )
	  (13					; arc dX of dX dY h in sequence
		X2 = X1+graph_cmd/scale_coef 
		stage=131
	  )
	  (131				; arc dY of dX dY h
		Y2 = Y1+graph_cmd/scale_coef 
		if( X1==X2 && Y1==Y2
		  then
			stage=0		; 0,0 - end of arc sequence
		  else
			stage=132
		)
	  )
	  (132				; arc h of dX dY h sequence
		stage=13			; sequence not finished

; The h is given as S=2 * H / L * 127
;  H = S*L/2/127
; we here don't manage the case if H > R (big arc: angle > 180)
		Arc_L = axlDistance( X1:Y1 X2:Y2)
		Arc_H = float(abs(graph_cmd ))*Arc_L/2/127
		clock_wise = (graph_cmd<0)
		when( mirror, clock_wise = !clock_wise)
		Arc_R = ((Arc_L/2)**2/Arc_H + Arc_H)/2
		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)
		Arc_R = Arc_R*size/font_upper 

		; draw the lines according to the entered string characters
		when( cmd_pen==1
			cur_path = _eskdPathArc( cur_path, TXY1, TXY2, width, clock_wise, nil, Arc_R )
		)
		X1 = X2
		Y1 = Y2
	  )
	  (122				; arc h of dX dY h
		stage=0			

; The h is given as S=2 * H / L * 127
;  H = S*L/2/127
; we here don't manage the case if H > R (big arc: angle > 180)
		Arc_L = axlDistance( X1:Y1 X2:Y2)
		Arc_H = float(abs(graph_cmd ))*Arc_L/2/127
		clock_wise = (graph_cmd<0)
		when( mirror, clock_wise = !clock_wise)
		
		Arc_R = ((Arc_L/2)**2/Arc_H + Arc_H)/2
		TXY1 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
		TXY2 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X2)*Xscale : yCoord(text_XY0)+float(Y2)*Yscale, text_XY0, mirror)
		Arc_R = Arc_R*size/font_upper 

		; draw the lines according to the entered string characters
		when( cmd_pen==1
			cur_path = _eskdPathArc( cur_path, TXY1, TXY2, width, clock_wise, nil, Arc_R )
		)
		X1 = X2
		Y1 = Y2
	  )
	  )	; stage
      ))	; graph_cmd  
	text_XY0 = axlGeoRotatePt( rot, xCoord(text_XY0)+float(X1)*Xscale : yCoord(text_XY0)+float(Y1)*Yscale, text_XY0, mirror)
	when( cur_path  path_list = cons( cur_path, path_list)  cur_path = nil )	; final flush
	list( path_list, text_XY0)
))

;============================================================================ layout
; Everything one layout pass needs, computed once from the style.
procedure( _eskdCtx( style)
	let( (size radial arcdir pen rbEff)
		size = eskdHeightEffective( style) || style->size
		radial = style->radial && numberp( style->radius) && (abs( style->radius) > 0.0001)
		arcdir = if( style->arcdir == -1 then -1 else 1)
		pen = style->pen
		; the radius the glyph ORIGINS ride on, so the COPPER edge of a normal glyph
		; lands on the circle asked for: the ink starts ESKD_FontBase units above
		; the origin, and the pen adds pen/2 beyond the ink
		rbEff = abs( style->radius) + arcdir*(ESKD_FontBase*size/ESKD_FontUnits - pen/2.0)
		when( rbEff < 0.0001  rbEff = 0.0001)
		list( nil 'size size 'k size / ESKD_FontUnits 'pen pen 'gapOn style->gapOn 'gap style->gap
			'radial radial 'arcdir arcdir 'rbEff rbEff 'rot style->rotate 'mirror style->mirror
			'width style->width 'tracking style->tracking 'just style->just)
	)
)

; Tangential distance two neighbours' origins must keep so the COPPER between
; glyph A and glyph B is at least the gap. The ink boxes are centrelines, so the
; pen adds a whole pen width between them. nil when either has no ink (a space).
procedure( _eskdNeedTangential( ctx codeA codeB)
	let( (ia ib k g)
		ia = eskdGlyphMetrics( codeA)
		ib = eskdGlyphMetrics( codeB)
		when( ia && ib && car( ia) && car( ib)
			k = ctx->size / ESKD_FontUnits
			g = ctx->pen
			when( ctx->gapOn  g = g + ctx->gap)
			g + (cadr( ia) - car( ib))*k
		)
	)
)

; The next glyph that has ink: spaces and unknown codes are looked THROUGH, so the
; pair either side of a space still gets its clearance. The space's own advance is
; not credited against it - it rides on top, so a word gap stays wider than a
; letter gap even where the letters are spread apart. A code without metrics has no
; ink: car( nil) is nil.
procedure( _eskdNextInked( codes)
	car( exists( c codes car( eskdGlyphMetrics( c))))
)

; Extra advance a straight pair needs beyond the font's own (0 when it has enough).
procedure( _eskdLinearExtra( ctx codeA codeB adv)
	let( (need)
		need = _eskdNeedTangential( ctx codeA codeB)
		if( need && (need > adv)  (need - adv)  0.0)
	)
)

; Where the glyph-local point (dx dy) of a glyph of advance 'a' lands, relative to
; the centre, when the glyph is placed at angle theta: perpendicular to the radius
; at its own middle, not at its leading edge.
procedure( _eskdGlyphPt( ctx theta a dx dy)
	let( (rb dir dth thm ax ay tx ty ox oy rot)
		rb = ctx->rbEff
		dir = ctx->arcdir
		dth = a / rb
		thm = theta + dth/2.0
		ax = rb*sin( thm)
		ay = (-dir)*rb*cos( thm)
		tx = cos( thm)
		ty = dir*sin( thm)
		ox = ax - (a/2.0)*tx
		oy = ay - (a/2.0)*ty
		rot = dir*thm
		list( ox + dx*cos( rot) - dy*sin( rot), oy + dx*sin( rot) + dy*cos( rot))
	)
)

; (x y rot_radians) of a glyph of advance 'a' placed at angle theta, relative to the centre.
procedure( _eskdRadialPlace( ctx theta a)
	let( (o)
		o = _eskdGlyphPt( ctx theta a 0.0 0.0)
		list( car( o), cadr( o), ctx->arcdir * (theta + a/ctx->rbEff/2.0))
	)
)

; Angular step from glyph A to glyph B on the circle: the natural advance, opened
; up only where the two would come closer than the gap. First a closed form (law
; of cosines) with a SHARED critical edge - both glyphs taken to reach the deeper of
; the two, which lands within ~10% - then up to four passes against the real
; distance between the two facing edges.
procedure( _eskdRadialStep( ctx codeA codeB adv)
	let( (ia ib k aA aB g yc pa pb rA rB phA phB cosd dth nat a1 a2 b1 b2 d)
		nat = adv / ctx->rbEff
		dth = nat
		ia = eskdGlyphMetrics( codeA)
		ib = eskdGlyphMetrics( codeB)
		when( ia && ib && car( ia) && car( ib)
			k = ctx->size / ESKD_FontUnits
			aA = nth( 4 ia)*k
			aB = nth( 4 ib)*k
			g = ctx->pen
			when( ctx->gapOn  g = g + ctx->gap)
			yc = if( ctx->arcdir == 1  max( cadddr( ia) cadddr( ib))  min( caddr( ia) caddr( ib)))
			yc = yc*k
			pa = _eskdGlyphPt( ctx 0.0 aA cadr( ia)*k yc)
			pb = _eskdGlyphPt( ctx 0.0 aB car( ib)*k yc)
			rA = axlDistance( pa 0.0:0.0)
			rB = axlDistance( pb 0.0:0.0)
			when( (rA > 0.0) && (rB > 0.0)
				phA = atan2( cadr( pa) car( pa))
				phB = atan2( cadr( pb) car( pb))
				cosd = (rA*rA + rB*rB - g*g)/(2.0*rA*rB)
				; cosd leaves [-1, 1] when rA and rB differ by more than g, or add up to less
				; than g; acos is NaN out there (acos( 1.0000000001), measured 15.12.2026)
				dth = acos( max( -1.0 min( 1.0 cosd))) - ctx->arcdir*(phB - phA)
			)
			a1 = _eskdGlyphPt( ctx 0.0 aA cadr( ia)*k caddr( ia)*k)	; A's trailing edge
			a2 = _eskdGlyphPt( ctx 0.0 aA cadr( ia)*k cadddr( ia)*k)
			for( i 1 4
				b1 = _eskdGlyphPt( ctx dth aB car( ib)*k caddr( ib)*k)	; B's leading edge
				b2 = _eskdGlyphPt( ctx dth aB car( ib)*k cadddr( ib)*k)
				d = ktlSegDist( a1 a2 b1 b2)
				when( d < g
					dth = dth + (g - d)/(ctx->rbEff*0.5)
				)
			)
			when( dth < nat  dth = nat)
		)
		dth
	)
)

; A glyph's advance along its own baseline, from where the pen ended. Whatever the
; end has off the baseline is dropped: '&' ended 2.793 font units low, '?' and 's'
; 0.1 high, and ESKD up to 3.1 carried that into the rest of the line.
procedure( _eskdAdvance( point end rot mirror)
	let( (dx dy dir perp off)
		dx = xCoord( end) - xCoord( point)
		dy = yCoord( end) - yCoord( point)
		perp = axlGeoRotatePt( rot 0.0:1.0 0.0:0.0 mirror)
		off = dx*xCoord( perp) + dy*yCoord( perp)
		if( abs( off) < 1.0e-9
		then axlDistance( point end)	; on the line: the distance, exactly as ESKD always took it
		else
			dir = axlGeoRotatePt( rot 1.0:0.0 0.0:0.0 mirror)
			dx*xCoord( dir) + dy*yCoord( dir)
		)
	)
)

; The advance of a glyph by its metrics, in design units, as the radial layout
; has always taken it (operand order kept, so the numbers do not move).
procedure( _eskdMetricAdvance( ctx code)
	let( (ink)
		ink = eskdGlyphMetrics( code)
		if( ink  nth( 4 ink)*ctx->size/ESKD_FontUnits  0.0)
	)
)

; Straight text. s0 is where the first glyph starts, measured from the placement
; point along the text. Returns (glyphs box end) - glyphs: ((code origin rot) ...),
; box: the ink (centreline) extents in the text's local frame, as axlGeoGetBBox gives
; them, end: the local x of the end of the last glyph's advance.
procedure( _eskdStraight( ctx codes origin s0)
	let( (rot mirror dir perp k point s corners glyphs code nxt end adv extra ink off)
		rot = ctx->rot
		mirror = ctx->mirror
		k = ctx->k
		dir = axlGeoRotatePt( rot 1.0:0.0 0.0:0.0 mirror)
		perp = axlGeoRotatePt( rot 0.0:1.0 0.0:0.0 mirror)
		point = if( s0 == 0.0
			origin
			(xCoord( origin) + s0*xCoord( dir)):(yCoord( origin) + s0*yCoord( dir)))
		s = s0
		corners = nil
		glyphs = nil
		while( codes
			code = car( codes)
			nxt = _eskdNextInked( cdr( codes))
			glyphs = cons( list( code point rot) glyphs)
			end = cadr( _eskdGlyph( code point ctx->size rot mirror 0.0 1.0))
			adv = _eskdAdvance( point end rot mirror)
			ink = eskdGlyphMetrics( code)
			when( ink && car( ink)
				corners = cons( list( s + car( ink)*k caddr( ink)*k) corners)
				corners = cons( list( s + cadr( ink)*k cadddr( ink)*k) corners)
			)
			; the next origin is where the pen ended, less whatever it has off the line
			off = (xCoord( end) - xCoord( point))*xCoord( perp) + (yCoord( end) - yCoord( point))*yCoord( perp)
			point = (xCoord( end) - off*xCoord( perp)):(yCoord( end) - off*yCoord( perp))
			s = s + adv
			when( nxt
				extra = _eskdLinearExtra( ctx code nxt adv)
				when( extra > 0.0
					s = s + extra
					point = (xCoord( point) + extra*xCoord( dir)):(yCoord( point) + extra*yCoord( dir))
				)
			)
			when( cdr( codes) && (ctx->tracking != 0.0)
				s = s + ctx->tracking
				point = (xCoord( point) + ctx->tracking*xCoord( dir)):(yCoord( point) + ctx->tracking*yCoord( dir))
			)
			codes = cdr( codes)
		)
		list( reverse( glyphs) when( corners axlGeoGetBBox( corners)) s)
	)
)

; Text on a circle around 'origin'. theta0: the angle the first glyph's leading
; edge starts at. Returns (glyphs box thetaFirst thetaEnd lastMiddle) - box is in
; the centre-relative, un-rotated frame; the angles say where the text starts and
; ends and where the last glyph's middle is (for justification).
procedure( _eskdRadial( ctx codes origin theta0)
	let( (rot mirror k theta code nxt ink aw lp point grot end adv step glyphs corners cx cy px py
		  (lastMid 0.0) (thEnd 0.0))
		rot = ctx->rot
		mirror = ctx->mirror
		k = ctx->k
		theta = theta0
		glyphs = nil
		corners = nil
		while( codes
			code = car( codes)
			nxt = _eskdNextInked( cdr( codes))
			ink = eskdGlyphMetrics( code)
			aw = _eskdMetricAdvance( ctx code)
			lp = _eskdRadialPlace( ctx theta aw)
			point = axlGeoRotatePt( rot (xCoord( origin) + car( lp)):(yCoord( origin) + cadr( lp)) origin mirror)
			grot = rot + (if( mirror -1.0 1.0) * axlRadToDeg( caddr( lp)))
			glyphs = cons( list( code point grot) glyphs)
			end = cadr( _eskdGlyph( code point ctx->size grot mirror 0.0 1.0))
			adv = _eskdAdvance( point end grot mirror)
			when( ink && car( ink)
				foreach( c list( list( car( ink) caddr( ink)) list( cadr( ink) caddr( ink))
								 list( cadr( ink) cadddr( ink)) list( car( ink) cadddr( ink)))
					cx = car( c)*k
					cy = cadr( c)*k
					px = car( lp) + cx*cos( caddr( lp)) - cy*sin( caddr( lp))
					py = cadr( lp) + cx*sin( caddr( lp)) + cy*cos( caddr( lp))
					corners = cons( list( px py) corners)
				)
			)
			lastMid = theta + aw/ctx->rbEff/2.0
			thEnd = theta + aw/ctx->rbEff
			step = adv / ctx->rbEff
			when( nxt
				step = _eskdRadialStep( ctx code nxt adv)
			)
			theta = theta + step
			when( cdr( codes) && (ctx->tracking != 0.0)
				theta = theta + ctx->tracking/ctx->rbEff
			)
			codes = cdr( codes)
		)
		list( reverse( glyphs) when( corners axlGeoGetBBox( corners)) theta0 thEnd lastMid)
	)
)

; Where each glyph of 'text' goes, and the extents of its ink. Returns a DPL:
;   ->glyphs  ((code origin rotDeg) ...), absolute
;   ->box     ((minx miny) (maxx maxy)) of the ink centrelines in the text's frame -
;             un-rotated, measured from the placement point (straight) or from
;             the centre (radial); nil when nothing has ink. Add pen/2 for copper.
;             Allegro's own bBox form (axlGeoGetBBox) since ktl 3.0; up to 2.0 it
;             was (minx maxx miny maxy).
;   ->ctx     the layout context (skeleton size, k, rbEff ...)
procedure( eskdLayout( text origin style)
	let( (ctx codes res first theta0 shift)
		ctx = _eskdCtx( style)
		codes = eskdCodes( text)
		; NOTE: no unary minus after another token in an argument list - SKILL reads
		; "a -(b)" as a subtraction. Negations are spelled 0.0 - x here.
		shift = 0.0
		if( ctx->radial
		then
			first = if( codes _eskdMetricAdvance( ctx car( codes)) 0.0)
			theta0 = 0.0 - (first/ctx->rbEff)/2.0
			res = _eskdRadial( ctx codes origin theta0)
			when( ctx->just == "Center"  shift = 0.0 - (nth( 2 res) + nth( 3 res))/2.0)
			when( ctx->just == "Right"   shift = 0.0 - nth( 4 res))
			unless( shift == 0.0
				res = _eskdRadial( ctx codes origin theta0 + shift)
			)
		else
			res = _eskdStraight( ctx codes origin 0.0)
			when( ctx->just == "Center"  shift = 0.0 - nth( 2 res)/2.0)
			when( ctx->just == "Right"   shift = 0.0 - nth( 2 res))
			unless( shift == 0.0
				res = _eskdStraight( ctx codes origin shift)
			)
		)
		list( nil 'glyphs car( res) 'box cadr( res) 'ctx ctx)
	)
)

; The strokes of one placed glyph - (code origin rotDeg) as eskdLayout gives it -
; with this style's pen width.
procedure( eskdGlyphPaths( glyph style)
	let( (ctx)
		ctx = _eskdCtx( style)
		car( _eskdGlyph( car( glyph) cadr( glyph) ctx->size caddr( glyph) ctx->mirror style->width 1.0))
	)
)

; Every stroke of 'text' laid out by 'style', as axlPath structures.
procedure( eskdStringPaths( text origin style)
	let( (lay size mirror width paths)
		lay = eskdLayout( text origin style)
		size = lay->ctx->size
		mirror = style->mirror
		width = style->width
		paths = nil
		foreach( g lay->glyphs
			paths = append( paths car( _eskdGlyph( car( g) cadr( g) size caddr( g) mirror width 1.0)))
		)
		paths
	)
)

;============================================================================ the gap check
; The centreline of a path as straight pieces: ((p q box) ...) - the two ends and the
; piece's box as axlGeoGetBBox gives it. An arc is walked in chords of at most 1/32 of
; a turn; a chord lies at most r*0.0048 inside its arc.
procedure( _eskdPathPieces( path)
	let( (segs prev c r a0 a1 sw n a p res)
		segs = axlPathGetPathSegs( path)
		prev = axlPathSegGetEndPoint( car( segs))		; the first segment is the start point
		res = nil
		foreach( s cdr( segs)
			c = axlPathSegGetArcCenter( s)
			p = axlPathSegGetEndPoint( s)
			if( c
			then
				r = axlDistance( prev c)
				a0 = atan2( yCoord( prev) - yCoord( c) xCoord( prev) - xCoord( c))
				a1 = atan2( yCoord( p) - yCoord( c) xCoord( p) - xCoord( c))
				sw = if( axlPathSegGetArcClockwise( s) a0 - a1 a1 - a0)
				while( sw <= 1.0e-9  sw = sw + axlRad360)
				n = max( 2 fix( sw / axlRad360 * 32.0) + 1)
				for( i 1 n
					a = if( axlPathSegGetArcClockwise( s) a0 - sw*i/n a0 + sw*i/n)
					p = if( i == n  axlPathSegGetEndPoint( s)
						(xCoord( c) + r*cos( a)):(yCoord( c) + r*sin( a)))
					res = cons( _eskdPiece( prev p) res)
					prev = p
				)
			else
				res = cons( _eskdPiece( prev p) res)
				prev = p
			)
		)
		res
	)
)

procedure( _eskdPiece( p q)
	list( p q axlGeoGetBBox( list( p q)))
)

; How far apart two boxes ((minx miny) (maxx maxy)) - a piece's or a glyph's - are, along
; the wider of the two axes: 0 when they overlap. A lower bound of the distance between
; anything inside them. (axlGeoIsBoxOverlap only says whether they overlap.)
procedure( _eskdBoxGap( a b)
	max( 0.0 xCoord( car( b)) - xCoord( cadr( a)) xCoord( car( a)) - xCoord( cadr( b))
		yCoord( car( b)) - yCoord( cadr( a)) yCoord( car( a)) - yCoord( cadr( b)))
)

; The smallest COPPER gap between any two glyphs of 'text' laid out by 'style' - the
; centreline distance less one pen (style->pen) - when it is below 'limit'. Returns
; (gap i j): the gap and the two glyphs (0-based, spaces counted), or nil when every
; pair keeps at least 'limit'. Every pair is measured, not only neighbours: a text on a
; circle longer than one turn lies on its own start, and close to the centre the
; neighbours of an inward text close up. Pairs whose boxes are 'limit' + pen apart are
; not walked.
procedure( eskdTightestGap( text origin style limit)
	let( (lay pen glyphs pieces boxes best bi bj n psI psJ bxi bxj d)
		lay = eskdLayout( text origin style)
		pen = lay->ctx->pen
		glyphs = lay->glyphs
		pieces = nil
		boxes = nil
		foreach( g glyphs
			let( (ps)
				ps = nil
				foreach( path eskdGlyphPaths( g style)  ps = append( _eskdPathPieces( path) ps))
				pieces = cons( ps pieces)
				boxes = cons( when( ps axlGeoGetBBox( foreach( mapcan q ps list( car( q) cadr( q))))) boxes)
			)
		)
		pieces = reverse( pieces)
		boxes = reverse( boxes)
		best = limit + pen				; centreline distance: only closer ones count
		bi = nil  bj = nil
		n = length( glyphs)
		for( i 0 n - 2
			psI = nth( i pieces)  bxi = nth( i boxes)
			when( bxi
				for( j i + 1 n - 1
					psJ = nth( j pieces)  bxj = nth( j boxes)
					when( bxj && (_eskdBoxGap( bxi bxj) < best)
						foreach( a psI
							foreach( b psJ
								when( _eskdBoxGap( caddr( a) caddr( b)) < best
									d = ktlSegDist( car( a) cadr( a) car( b) cadr( b))
									when( d < best  best = d  bi = i  bj = j)
								)
							)
						)
					)
				)
			)
		)
		when( bi  list( best - pen bi bj))
	)
)

; ************* Metrics of each glyph, in FONT UNITS (font_upper = 40 = RS_text_size).
; Measured from the font data itself (pen commands fully interpreted, arcs included).
; Scale-invariant: mm = units * RS_text_size/40 ; the stroke adds width/2 around the ink.
; Returns (xmin xmax ymin ymax advance). A blank glyph (space) has nil ink but a real
; advance, so gap checks must test car(ink), not just ink.
procedure( eskdGlyphMetrics( char )
  caseq( char
    (32 (list nil nil nil nil 16.00))
    (33 (list 6.00 6.00 2.00 38.00 12.00))
    (34 (list 6.00 18.00 30.00 38.00 24.00))
    (35 (list 3.00 27.00 2.00 38.00 32.00))
    (36 (list 6.00 22.00 2.00 38.00 28.00))
    (37 (list 6.00 38.00 2.00 38.00 44.00))
    (38 (list 6.00 30.00 -0.79 38.07 39.81))
    (39 (list 6.00 8.00 30.00 38.00 14.00))
    (40 (list 6.02 10.00 -2.00 42.00 16.00))
    (41 (list 6.00 9.98 -2.00 42.00 16.00))
    (42 (list 6.00 18.00 26.00 38.00 24.00))
    (43 (list 6.00 22.00 6.00 22.00 28.00))
    (44 (list 6.00 8.00 -6.00 2.00 14.00))
    (45 (list 6.00 22.00 14.00 14.00 28.00))
    (46 (list 6.00 6.00 2.00 4.00 12.00))
    (47 (list 6.00 22.00 2.00 38.00 28.00))
    (48 (list 5.97 22.03 1.98 38.02 28.00))
    (49 (list 6.00 14.00 2.00 38.00 20.00))
    (50 (list 6.00 22.01 2.00 38.00 28.00))
    (51 (list 6.00 22.00 2.00 38.00 28.00))
    (52 (list 6.00 26.00 2.00 38.00 32.00))
    (53 (list 6.00 22.00 2.00 38.00 28.00))
    (54 (list 6.00 22.06 2.00 38.00 28.00))
    (55 (list 6.00 22.00 2.00 38.00 28.00))
    (56 (list 6.00 22.00 2.00 38.00 28.00))
    (57 (list 6.15 22.15 2.00 38.02 28.15))
    (58 (list 6.00 6.00 6.00 22.00 12.00))
    (59 (list 6.00 8.00 -6.00 18.00 14.00))
    (60 (list 6.00 22.00 8.00 20.00 28.00))
    (61 (list 6.00 22.00 8.00 20.00 28.00))
    (62 (list 6.00 22.00 8.00 20.00 28.00))
    (63 (list 6.00 21.96 2.10 38.03 28.00))
    (64 (list 6.00 38.00 -10.00 38.00 44.00))
    (65 (list 6.00 30.00 2.00 38.00 36.00))
    (66 (list 6.00 26.00 2.00 38.00 32.00))
    (67 (list 6.00 22.00 2.00 38.00 28.00))
    (68 (list 6.00 26.00 2.00 38.00 32.00))
    (69 (list 6.00 22.00 2.00 38.00 28.00))
    (70 (list 6.00 22.00 2.00 38.00 28.00))
    (71 (list 6.00 26.00 2.00 38.00 32.00))
    (72 (list 6.00 26.00 2.00 38.00 32.00))
    (73 (list 6.00 6.00 2.00 38.00 12.00))
    (74 (list 6.00 18.00 2.00 38.00 24.00))
    (75 (list 6.00 26.20 2.00 38.00 32.20))
    (76 (list 6.00 22.00 2.00 38.00 28.00))
    (77 (list 6.00 30.00 2.00 38.00 36.00))
    (78 (list 6.00 26.00 2.00 38.00 32.00))
    (79 (list 6.00 26.00 2.00 38.00 32.00))
    (80 (list 6.00 26.00 2.00 38.00 32.00))
    (81 (list 6.00 30.00 2.00 38.00 36.00))
    (82 (list 6.00 26.00 2.00 38.00 32.00))
    (83 (list 6.00 26.00 2.00 38.00 32.00))
    (84 (list 6.00 26.00 2.00 38.00 32.00))
    (85 (list 6.00 26.00 2.00 38.00 32.00))
    (86 (list 6.00 30.00 2.00 38.00 36.00))
    (87 (list 6.00 38.00 2.00 38.00 44.00))
    (88 (list 6.00 30.00 2.00 38.00 36.00))
    (89 (list 6.00 30.00 2.00 38.00 36.00))
    (90 (list 6.00 26.00 2.00 38.00 32.00))
    (91 (list 6.00 10.00 -2.00 42.00 16.00))
    (92 (list 6.00 22.00 2.00 38.00 28.00))
    (93 (list 6.00 10.00 -2.00 42.00 16.00))
    (94 (list 6.00 18.00 48.00 54.00 24.00))
    (95 (list 0.00 22.00 -10.00 -10.00 22.00))
    (96 (list 6.00 14.00 48.00 54.00 20.00))
    (97 (list 6.00 22.00 2.00 26.00 28.00))
    (98 (list 6.00 22.00 2.00 38.00 28.00))
    (99 (list 6.00 18.00 2.00 26.00 24.00))
    (100 (list 6.00 22.00 2.00 38.00 28.00))
    (101 (list 6.00 22.00 2.00 26.00 28.00))
    (102 (list 6.00 18.00 2.00 38.00 24.00))
    (103 (list 6.00 22.00 -10.00 26.00 28.00))
    (104 (list 6.00 22.00 2.00 38.00 28.00))
    (105 (list 6.00 6.00 2.00 38.00 12.00))
    (106 (list 6.00 14.00 -10.00 38.00 20.00))
    (107 (list 6.00 22.00 2.00 38.00 28.00))
    (108 (list 6.00 10.00 2.00 38.00 16.00))
    (109 (list 6.00 30.00 2.00 26.00 36.00))
    (110 (list 6.00 22.00 2.00 26.00 28.00))
    (111 (list 6.00 22.00 2.00 26.00 28.00))
    (112 (list 6.00 22.00 -10.00 26.00 28.00))
    (113 (list 6.00 22.00 -10.00 26.00 28.00))
    (114 (list 6.00 18.00 2.00 26.00 24.00))
    (115 (list 5.87 22.07 2.00 26.00 28.10))
    (116 (list 6.00 18.00 2.00 38.00 24.00))
    (117 (list 6.00 22.00 2.00 26.00 28.00))
    (118 (list 6.00 22.00 2.00 26.00 28.00))
    (119 (list 6.00 30.00 2.00 26.00 36.00))
    (120 (list 6.00 22.00 2.00 26.00 28.00))
    (121 (list 6.00 22.00 -10.00 26.00 28.00))
    (122 (list 6.00 22.00 2.00 26.00 28.00))
    (123 (list 6.00 14.00 -2.00 42.00 20.00))
    (124 (list 6.00 6.00 -16.00 60.00 12.00))
    (125 (list 6.00 14.00 -2.00 42.00 20.00))
    (126 (list 6.00 22.00 18.02 21.98 28.00))
    (168 (list 6.00 22.00 2.00 50.00 28.00))
    (184 (list 6.00 22.00 2.00 38.00 28.00))
    (185 (list 6.00 44.00 2.00 38.00 50.00))
    (192 (list 6.00 30.00 2.00 38.00 36.00))
    (193 (list 6.00 26.00 2.00 38.00 32.00))
    (194 (list 6.00 26.00 2.00 38.00 32.00))
    (195 (list 6.00 22.00 2.00 38.00 28.00))
    (196 (list 6.00 30.00 -2.00 38.00 36.00))
    (197 (list 6.00 22.00 2.00 38.00 28.00))
    (198 (list 6.00 34.00 2.00 38.00 40.00))
    (199 (list 6.00 24.00 2.00 38.02 30.00))
    (200 (list 6.00 26.00 2.00 38.00 32.00))
    (201 (list 6.00 26.00 2.00 46.00 32.00))
    (202 (list 6.00 26.20 2.00 38.00 32.20))
    (203 (list 6.00 26.00 2.00 38.00 32.00))
    (204 (list 6.00 30.00 2.00 38.00 36.00))
    (205 (list 6.00 26.00 2.00 38.00 32.00))
    (206 (list 6.00 26.00 2.00 38.00 32.00))
    (207 (list 6.00 26.00 2.00 38.00 32.00))
    (208 (list 6.00 26.00 2.00 38.00 32.00))
    (209 (list 6.00 22.00 2.00 38.00 28.00))
    (210 (list 6.00 26.00 2.00 38.00 32.00))
    (211 (list 6.00 26.00 2.00 38.00 32.00))
    (212 (list 6.00 34.00 2.00 38.00 40.00))
    (213 (list 6.00 30.00 2.00 38.00 36.00))
    (214 (list 6.00 30.00 -6.00 38.00 36.00))
    (215 (list 6.00 26.00 2.00 38.00 32.00))
    (216 (list 6.00 34.00 2.00 38.00 40.00))
    (217 (list 6.00 38.00 -6.00 38.00 44.00))
    (218 (list 6.00 34.00 2.00 38.00 40.00))
    (219 (list 6.00 30.00 2.00 38.00 36.00))
    (220 (list 6.00 26.00 2.00 38.00 32.00))
    (221 (list 6.00 26.00 2.00 38.00 32.00))
    (222 (list 6.00 34.00 2.00 38.00 40.00))
    (223 (list 6.00 26.00 2.00 38.00 32.00))
    (224 (list 6.00 28.00 2.00 26.00 34.00))
    (225 (list 6.00 22.00 2.00 38.00 28.00))
    (226 (list 6.00 22.00 2.00 37.99 28.00))
    (227 (list 5.67 20.00 1.95 26.03 26.00))
    (228 (list 6.00 22.00 2.00 38.00 28.00))
    (229 (list 6.00 22.00 2.00 26.00 28.00))
    (230 (list 6.00 30.00 2.00 26.00 36.00))
    (231 (list 6.00 20.00 1.97 26.03 26.00))
    (232 (list 6.00 22.00 2.00 26.00 28.00))
    (233 (list 6.00 22.00 2.00 38.00 28.00))
    (234 (list 6.00 22.00 2.00 26.00 28.00))
    (235 (list 6.00 22.00 2.00 26.00 28.00))
    (236 (list 6.00 26.00 2.00 26.00 32.00))
    (237 (list 6.00 22.00 2.00 26.00 28.00))
    (238 (list 6.00 22.00 2.00 26.00 28.00))
    (239 (list 6.00 22.00 2.00 26.00 28.00))
    (240 (list 6.00 22.00 -10.00 26.00 28.00))
    (241 (list 6.00 18.00 2.00 26.00 24.00))
    (242 (list 6.00 30.00 2.00 26.00 36.00))
    (243 (list 6.00 22.00 -10.00 26.00 28.00))
    (244 (list 6.00 30.00 -10.00 34.00 36.00))
    (245 (list 6.00 22.00 2.00 26.00 28.00))
    (246 (list 6.00 26.00 -4.00 26.00 32.00))
    (247 (list 6.00 22.00 2.00 26.00 28.00))
    (248 (list 6.00 30.00 2.00 26.00 36.00))
    (249 (list 6.00 34.00 -4.00 26.00 40.00))
    (250 (list 6.00 26.00 2.00 26.00 32.00))
    (251 (list 6.00 26.00 2.00 26.00 32.00))
    (252 (list 6.00 22.00 2.00 26.00 28.00))
    (253 (list 6.00 22.00 2.00 26.00 28.00))
    (254 (list 6.00 28.00 2.00 26.00 34.00))
    (255 (list 6.00 22.00 2.00 26.00 28.00))
    (t nil)
  )
)

; ************* This reads the character graphics from the current font data
; 2 - pen up
; 1 - pen down
; 8 - move dX dY
; 0 - end
; 9 - sequence of moves dx, dy, ..., 0,0
; 10 - arc R 0xSN
; 13 - sequence of arcs dx, dy, h, ...., 0,0
procedure( eskdGlyphProgram( char )
  caseq( char

; *32 5 SPACE
    (32 (list 2 8 16 0 0))

; *33 17 ! EXCLAMATION MARK			; номер 33  17 точек  "!"
    (33 (list 2 8 6 2 1 0x24 2 0xA4 1 8 0 24 2 8 6 -38 0))

; *34 19 " QUOTATION MARK
    (34 (list 2 8 6 30 1 8 2 8 2 0xA0 1 8 -2 -8 2 8 8 -30 0))

; *35 27 N LATIN CAPITAL LETTER N
;    (35 (list 2 8 6 2 1 9 0 36 20 -36 0 36 0 0 2 8 4 -4 1 10 4 0x40 2 8 10 -34 0))
; *35      # SYMBOL #
;    (35 (list 2 8 6 2 1 8 10 36 2 8 12 0 1 8 -10 -36 2 8 -15 10 1 8 24 0 2 8 -20 16 1 8 24 0 2 8 6 -28 0))
    (35 (list 2 8 6 2 1 8   8 36 2 8 10 0 1 8   -8 -36 2 8 -13 10 1 8 20 0 2 8 -16 16 1 8 20 0 2 8 5 -28 0))

; *36 39 $ DOLLAR SIGN
    (36 (list 2 8 14 2 1 8 0 36 2 8 8 -6 1 12 -8 2 16 0x28 12 -3 -11 98 8 10 -6 12 -3 -11 -98
 0x28 12 -8 2 -16 2 8 22 -8 0))

; *37 29 % PERCENT SIGN
    (37 (list 2 8 6 2 1 8 32 36 2 8 -20 -6 1 10 6 0x00 2 8 8 -24 1 10 6 0x40 2 8 18 -8 0))

; *38 41 & AMPERSAND
    (38 (list 2 8 30 14 1 3 10 4 2 8 -72 -54 3 2 12 -89 76 -102 4 4 8 31 45 3 4 4 10 11 68 187
 0 6 0x76 8 17 -27 2 8 10 -2 0))

; *39 13 ' APOSTROPHE = APOSTROPHE-QUOTE
    (39 (list 2 8 6 30 1 8 2 8 2 8 6 -38 0))

; *40 14  LEFT PARENTHESIS = OPENING PARENTHESIS
    (40 (list 2 8 10 42 1 12 0 -44 23 2 8 6 2 0))

; *41 14  RIGHT PARENTHESIS = CLOSING PARENTHESIS
    (41 (list 2 8 6 -2 1 12 0 44 23 2 8 10 -42 0))

; *42 29 ; *
    (42 (list 2 8 8 38 1 8 8 -12 2 8 -8 0 1 8 8 12 2 8 -10 -6 1 8 12 0 2 8 6 -32 0))

; *43 19 + PLUS SIGN
    (43 (list 2 8 14 6 1 8 0 16 2 0x8A 1 8 16 0 2 8 6 -14 0))

; *44 11   COMMA
    (44 (list 2 0x6E 1 8 2 8 2 8 6 -2 0))

; *45 13 - HYPHEN-MINUS
    (45 (list 2 8 6 14 1 8 16 0 2 8 6 -14 0))

; *46 11 . FULL STOP
    (46 (list 2 8 6 2 1 0x24 2 8 6 -4 0))

; *47 13 / SOLIDUS = SLASH
    (47 (list 2 8 6 2 1 8 16 36 2 8 6 -38 0))

; *48 25 0 DIGIT ZERO
    (48 (list 2 8 10 4 1 13 0 32 -32 8 0 -64 0 -32 -32 -8 0 -64 0 0 2 8 18 -4 0))

; *49 14 1 DIGIT ONE
    (49 (list 2 8 14 2 1 8 0 36 0x8A 2 8 14 -30 0))

; *50 32 2 DIGIT TWO
    (50 (list 2 8 6 32 1 12 8 6 -43 3 10 12 68 -122 -75 4 2 8 -74 -119 4 10 3 2 8 16 0 2 8 6
 -2 0))

; *51 25 3 DIGIT THREE
    (51 (list 2 8 6 38 1 0x80 10 8 -0x24 5 0x48 6 10 8 -0x22 0x4C 10 8 -0x02 0x88 2 8 22 -2 0))

; *52 24 4 DIGIT FOUR
    (52 (list 2 8 14 38 1 8 -8 -28 8 20 0 2 8 -6 8 1 8 0 -16 2 8 12 -2 0))

; *53 23 5 DIGIT FIVE
    (53 (list 2 8 6 2 1 0x80 10 8 0x62 0x44 10 8 0x02 0x88 8 0 16 0xE0 2 8 8 -38 0))

; *54 25 6 DIGIT SIX
    (54 (list 2 8 18 38 1 12 -12 -16 38 0xCC 12 16 0 127 0x44 12 -8 8 63 0x88 2 8 22 -22 0))

; *55 17 7 DIGIT SEVEN
    (55 (list 2 8 14 2 1 8 8 36 8 -16 0 0x4C 2 8 22 -34 0))

; *56 24 8 DIGIT EIGHT
    (56 (list 2 8 14 22 1 10 8 0x60 2 0x8A 1 10 8 -0x44 0x4C 10 8 -0x04 0x44 2 8 22 -14 0))

; *57 25 9 DIGIT NINE
    (57 (list 2  8 10 2 1     11 108 0 0 18 0x62    0xB4    10 8 0x04   0x4C   10 8 0x42  
  0x80 2    8 6 -18 0))


; *58 13 : COLON
    (58 (list 2 0x62 1 0x24 2 0xC4 1 0x24 2 8 6 -22 0))

; *59 15
    (59 (list 2 0x6E 1 8 2 8 2 0xE4 1 0x24 2 8 6 -18 0))

; *60 16 < LESS-THAN SIGN
    (60 (list 2 8 22 20 1 8 -16 -6 8 16 -6 2 8 6 -8 0))

; *61 19 = EQUALS SIGN
    (61 (list 2 8 6 8 1 8 16 0 2 0xC4 1 8 -16 0 2 8 22 -20 0))

; *62 16 > GREATER-THAN SIGN
    (62 (list 2 8 6 8 1 8 16 6 8 -16 6 2 8 22 -20 0))

; *63 34 ? QUESTION MARK
    (63 (list 2 8 6 36 1 12 10 2 -16 3 10 12 42 -102 -85 8 -45 -45 12 -17 -42 25 4 10 0x5C
 2 0xAC 1 0x2C 2 8 14 -2 0))

; *64 40 @ COMMERCIAL AT
    (64 (list 2 8 20 -10 1 10 14 -0x62 8 0 18 10 16 -0x44 8 0 -15 10 5 -0x04 8 0 19 8 -6 0
 10 6 0x22 8 0 -12 10 6 0x44 2 8 16 -8 0))

; *65 28 A LATIN CAPITAL LETTER A
    (65 (list 2 8 6 2 1 8 12 36 8 12 -36 3 2 2 8 -7 20 1 8 -34 0 2 8 53 -24 4 2 0))

; *66 25 B LATIN CAPITAL LETTER B
    (66 (list 2 8 6 2 1 0xA0 10 10 0x64 0xA8 2 0xA0 1 10 8 0x64 0xA8 8 0 -36 2 8 26 -2 0))

; *67 21 C LATIN CAPITAL LETTER C
    (67 (list 2 8 22 2 1 0x78 10 9 -0x62 8 0 18 10 9 -0x42 0x70 2 8 6 -38 0))

; *68 22 D LATIN CAPITAL LETTER D
    (68 (list 2 8 6 2 1 0x90 10 11 0x62 0xE4 10 11 0x02 0x98 8 0 -36 2 8 26 -2 0))

; *69 25 E LATIN CAPITAL LETTER E
    (69 (list 2 8 22 2 1 9 -16 0 0 36 16 0 0 0 2 8 -4 -16 1 0xC8 2 8 22 -22 0))

; *70 24 F LATIN CAPITAL LETTER F
    (70 (list 2 8 6 2 1 8 0 36 8 16 0 2 8 -16 -16 1 8 16 0 2 8 6 -22 0))

; *71 25 G LATIN CAPITAL LETTER G
    (71 (list 2 8 20 22 1 0x60 8 0 -20 0xA8 10 10 -0x62 8 0 16 10 10 -0x42 0xA0 2 8 6 -38 0))

; *72 29 H LATIN CAPITAL LETTER H
    (72 (list 2 8 6 2 1 8 0 36 2 8 0 -16 1 8 20 0 2 8 0 16 1 8 0 -36 2 8 6 -2 0))

; *73 13 I LATIN CAPITAL LETTER I
    (73 (list 2 8 6 2 1 8 0 36 2 8 6 -38 0))

; *74 17 J LATIN CAPITAL LETTER J
    (74 (list 2 8 6 2 1 0x40 10 8 0x62 8 0 28 2 8 6 -38 0))

; *75 37 K LATIN CAPITAL LETTER K
    (75 (list 2 8 6 2 1 8 0 36 2 8 20 0 1 8 -20 -22 3 10 2 8 77 85 4 10 3 2 1 8 25 -45 4 2
 2 8 6 -2 0))

; *76 16 L LATIN CAPITAL LETTER L
    (76 (list 2 8 6 38 1 8 0 -36 8 16 0 2 8 6 -2 0))

; *77 21 M LATIN CAPITAL LETTER M
    (77 (list 2 8 6 2 1 9 0 36 12 -20 12 20 0 -36 0 0 2 8 6 -2 0))

; *78 19 N LATIN CAPITAL LETTER N
    (78 (list 2 8 6 2 1 9 0 36 20 -36 0 36 0 0 2 8 6 -38 0))

; *79 22 O LATIN CAPITAL LETTER O
    (79 (list 2 8 6 12 1 8 0 16 10 10 -0x44 8 0 -16 10 10 -0x04 2 8 26 -12 0))

; *80 22 P LATIN CAPITAL LETTER P
    (80 (list 2 8 6 2 1 8 0 36 8 10 0 10 10 -0x24 8 -10 0 2 8 26 -18 0))

; *81 30 Q LATIN CAPITAL LETTER Q
    (81 (list 2 8 6 12 1 8 0 16 10 10 -0x44 8 0 -16 10 10 -0x04 2 8 14 -2 1 8 10 -8 2 8 6 -2 0))

; *82 28 R LATIN CAPITAL LETTER R
    (82 (list 2 8 6 2 1 8 0 36 8 10 0 10 10 -0x24 8 -10 0 2 0xC0 1 8 8 -16 2 8 6 -2 0))

; *83 37 S LATIN CAPITAL LETTER S
    (83 (list 2 8 24 36 1 12 -10 2 12 3 10 4 2 12 -18 -76 100 8 56 -28 12 -18 -76 -100 4 10
 3 2 12 -12 4 -18 2 8 26 -6 0))

; *84 19 T LATIN CAPITAL LETTER T
    (84 (list 2 8 16 2 1 8 0 36 2 0xA8 1 8 20 0 2 8 6 -38 0))

; *85 19 U LATIN CAPITAL LETTER U
    (85 (list 2 8 6 38 1 8 0 -26 10 10 0x44 8 0 26 2 8 6 -38 0))

; *86 16 V LATIN CAPITAL LETTER V
    (86 (list 2 8 6 38 1 8 12 -36 8 12 36 2 8 6 -38 0))

; *87 21 W LATIN CAPITAL LETTER W
    (87 (list 2 8 6 38 1 9 8 -36 8 24 8 -24 8 36 0 0 2 8 6 -38 0))

; *88 21 X LATIN CAPITAL LETTER X
    (88 (list 2 8 6 38 1 8 24 -36 2 8 0 36 1 8 -24 -36 2 8 30 -2 0))

; *89 22 Y LATIN CAPITAL LETTER Y
    (89 (list 2 8 6 38 1 8 12 -18 5 8 12 18 6 1 8 0 -18 2 8 18 -2 0))

; *90 19 Z LATIN CAPITAL LETTER Z
    (90 (list 2 8 6 38 1 9 20 0 -20 -36 20 0 0 0 2 8 6 -2 0))
; *91 19 [ LEFT SQUARE BRACKET = OPENING SQUARE BRACKET
    (91 (list 2 8 10 42 1 9 -4 0 0 -44 4 0 0 0 2 8 6 2 0))

; *92 13 \ REVERSE SOLIDUS = BACKSLASH
    (92 (list 2 8 6 38 1 8 16 -36 2 8 6 -2 0))

; *93 19 ] RIGHT SQUARE BRACKET = CLOSING SQUARE BRACKET
    (93 (list 2 8 6 42 1 9 4 0 0 -44 -4 0 0 0 2 8 10 2 0))

; *94 12 ^ CIRCUMFLEX ACCENT = SPACING CIRCUMFLEX
    (94 (list 2 8 6 48 1 0x62 0x6E 2 8 6 -48 0))

; *95 9 _ LOW LINE - 22 units (44 in Akulin's addeskd.il; the owner's eskd.il, ktl 1.3)
    (95 (list 2 0xAC 1 8 22 0 2 0xA4 0))

; *96 13 ` GRAVE ACCENT = SPACING GRAVE
    (96 (list 2 8 6 54 1 8 8 -6 2 8 6 -48 0))

; *97 22 a
    (97 (list 2 8 8 26 1 0x70 10 7 -0x22 8 0 -17 0xA8 10 6 -0x64 0xA0 2 8 6 -14 0))

; *98 22 b
    (98 (list 2 8 6 38 1 8 0 -36 0x90 10 7 0x62 0xA4 10 7 0x02 0x98 2 8 22 -26 0))

; *99 19 c
    (99 (list 2 8 18 2 1 0x58 10 7 -0x62 0xA4 10 7 -0x42 0x50 2 8 6 -26 0))

; *100 22 d
    (100 (list 2 8 22 38 1 8 0 -36 0x98 10 7 -0x62 0xA4 10 7 -0x42 0x90 2 8 6 -26 0))

; *101 22 e
    (101 (list 2 8 22 2 1 0xA8 10 6 -0x62 0xA4 10 8 -0x44 0x4C 8 -16 0 2 8 22 -14 0))

; *102 20 f
    (102 (list 2 8 10 2 1 8 0 28 10 8 -0x42 2 0xCA 1 0xC0 2 8 6 -26 0))

; *103 26 g
    (103 (list 2 8 8 -10 1 0x70 10 7 0x62 8 0 29 0x98 10 7 0x22 0xAC 10 7 0x42 0x90 2 8 6 -2 0))

; *104 23 h
    (104 (list 2 8 6 2 1 8 0 36 2 0xCC 1 0x90 10 7 -0x22 8 0 -17 2 8 6 -2 0))

; *105 17 i
    (105 (list 2 8 6 2 1 8 0 24 2 0xA4 1 0x24 2 8 6 -38 0))

; *106 20 j
    (106 (list 2 8 6 -10 1 10 8 0x62 8 0 28 2 0xA4 1 0x24 2 8 6 -38 0))

; *107 29 k
    (107 (list 2 8 6 2 1 8 0 36 2 8 16 -16 1 8 -16 -8 2 8 8 4 1 8 8 -16 2 8 6 -2 0))

; *108 16 l
    (108 (list 2 8 10 2 1 10 4 -0x62 8 0 32 2 8 10 -38 0))

; *109 28 m
    (109 (list 2 8 6 2 1 8 0 24 8 17 0 10 7 -0x22 8 0 -17 2 0xC8 1 8 0 24 2 8 18 -26 0))

; *110 20 n
    (110 (list 2 8 6 2 1 8 0 24 0x90 10 7 -0x22 8 0 -17 2 8 6 -2 0))

; *111 18 o
    (111 (list 2 8 6 18 1 10 8 -0x44 0x8C 10 8 -0x04 0x84 2 8 22 -18 0))

; *112 22 p
    (112 (list 2 8 6 -10 1 8 0 36 0x90 10 7 -0x22 0xAC 10 7 -0x02 0x98 2 8 22 -2 0))

; *113 22 q
    (113 (list 2 8 22 -10 1 8 0 36 0x98 10 7 0x22 0xAC 10 7 0x42 0x90 2 8 6 -2 0))

; *114 15 r
    (114 (list 2 8 6 2 1 8 0 24 0xC0 0x4C 2 8 6 -22 0))

; *115 33 s
    (115 (list 2 8 20 24 1 12 -9 2 12 3 10 12 -27 -91 100 8 110 -53 12 -22 -95 -100 12 -110
 20 -18 4 10 2 8 22 -4 0))

; *116 19 t
    (116 (list 2 8 10 2 1 8 0 36 2 8 -4 -12 1 0xC0 2 8 6 -26 0))

; *117 20 u
    (117 (list 2 8 6 26 1 8 0 -17 10 7 0x42 0x90 8 0 24 2 8 6 -26 0))

; *118 16 v
    (118 (list 2 8 6 26 1 8 8 -24 8 8 24 2 8 6 -26 0))

; *119 21 w
    (119 (list 2 8 6 26 1 9 6 -24 6 16 6 -16 6 24 0 0 2 8 6 -26 0))

; *120 21 x
    (120 (list 2 8 6 2 1 8 16 24 2 8 -16 0 1 8 16 -24 2 8 6 -2 0))

; *121 22 y
    (121 (list 2 8 6 -10 1 0x40 8 12 36 2 8 -16 0 1 8 8 -24 2 8 14 -2 0))

; *122 19 z
    (122 (list 2 8 6 26 1 9 16 0 -16 -24 16 0 0 0 2 8 6 -2 0))

; *123 26 { LEFT CURLY BRACKET = OPENING CURLY BRACKET
    (123 (list 2 8 14 -2 1 12 -4 5 -45 0xD4 10 4 0x02 10 4 0x62 0xD4 12 4 5 -45 2 8 6 -42 0))

; *124 13 | VERTICAL LINE = VERTICAL BAR
    (124 (list 2 8 6 60 1 8 0 -76 2 8 6 16 0))

; *125 26 } RIGHT CURLY BRACKET = CLOSING CURLY BRACKET
    (125 (list 2 8 6 -2 1 12 4 5 45 0xD4 10 4 -0x42 10 4 -0x62 0xD4 12 -4 5 45 2 8 14 -42 0))

; *126 18 ~ TILDE
    (126 (list 2 8 6 20 1 12 8 0 -63 12 8 0 63 2 8 6 -20 0))

; *168 4  CYRILLIC CAPITAL LETTER IO
    (168 (list 7 0x45 5 2 8 -20 48 1 0x24 2 0xC0 1 0x2C 6 0))

; *192 24  CYRILLIC CAPITAL LETTER A
    (192 (list 2 8 6 2 1 8 12 36 8 12 -36 2 8 -20 10 1 8 16 0 2 8 10 -12 0))

; *0411 27  CYRILLIC CAPITAL LETTER BE
    (193 (list 2 8 6 2 5 1 8 0 36 8 16 0 6 8 10 0 10 10 0x64 8 -10 0 2 8 26 -22 0))

; *0412 32  CYRILLIC CAPITAL LETTER VE
    (194 (list 2 5 8 6 2 1 8 0 36 8 10 0 10 8 -0x24 5 8 -10 0 6 10 10 -0x24 8 -10 0 6 2 8 32 0 0))

; *0413 16  CYRILLIC CAPITAL LETTER GHE
    (195 (list 2 8 6 2 1 8 0 36 8 16 0 2 8 6 -38 0))

; *0414 33  CYRILLIC CAPITAL LETTER DE
    (196 (list 2 8 6 -2 1 8 0 4 8 24 0 8 0 -4 2 8 -20 4 1 8 4 36 8 12 0 8 0 -36 2 8 10 -2 0))

; *0415 29  CYRILLIC CAPITAL LETTER IE
    (197 (list 2 8 6 2 5 1 8 0 36 8 16 0 2 8 -16 -16 1 8 12 0 6 8 16 0 2 8 6 -2 0))

; *0416 37  CYRILLIC CAPITAL LETTER ZHE
    (198 (list 2 8 6 2 1 8 10 20 5 8 -10 16 6 8 8 0 5 8 10 16 6 8 10 -20 2 8 -14 0 1 8 0 36 2
 8 20 -38 0))

; *0417 34  CYRILLIC CAPITAL LETTER ZE
    (199 (list 2 5 8 6 4 1 12 8 -2 15 10 10 0x64 2 8 -2 0 1 8 4 0 10 8 0x64 12 -10 -2 15 2 6
 8 30 0 0))

; *0418 19  CYRILLIC CAPITAL LETTER I
    (200 (list 2 8 6 38 1 8 0 -36 8 20 36 8 0 -36 2 8 6 -2 0))

; *0419 15  CYRILLIC CAPITAL LETTER SHORT I
    (201 (list 7 200 5 2 8 -20 46 1 8 8 0 2 6 0))

; *041A 4  CYRILLIC CAPITAL LETTER KA
    (202 (list 7 0x4B 0))

; *041B 19  CYRILLIC CAPITAL LETTER EL
    (203 (list 2 8 6 2 1 8 10 36 8 10 0 8 0 -36 2 8 6 -2 0))

; *041C 4  CYRILLIC CAPITAL LETTER EM
    (204 (list 7 0x4D 0))

; *041D 4  CYRILLIC CAPITAL LETTER EN
    (205 (list 7 0x48 0))

; *041E 4  CYRILLIC CAPITAL LETTER O
    (206 (list 7 0x4F 0))

; *041F 4  CYRILLIC CAPITAL LETTER PE
    (207 (list 2 8 6 2 1 8 0 36 8 20 0 8 0 -36 2 8 6 -2 0)) 

; *0420 4  CYRILLIC CAPITAL LETTER ER
    (208 (list 7 0x50 0))

; *0421 4  CYRILLIC CAPITAL LETTER ES
    (209 (list 7 0x43 0))

; *0422 4  CYRILLIC CAPITAL LETTER TE
    (210 (list 7 0x54 0))

; *0423 35  CYRILLIC CAPITAL LETTER U
    (211 (list 2 5 8 8 2 1 8 12 0 10 6 0x62 8 0 30 2 8 0 -20 1 8 -10 0 10 10 -0x62 8 0 10 6
 2 8 32 0 0))

; *0424 32  CYRILLIC CAPITAL LETTER EF
    (212 (list 2 8 20 2 5 1 8 0 36 2 8 -3 -6 1 10 11 0x24 8 6 0 10 11 0x64 8 -6 0 2 6 8 20 -2 0))

; *0425 4  CYRILLIC CAPITAL LETTER HA
    (213 (list 7 0x58 0))

; *0426 27  CYRILLIC CAPTIAL LETTER TSE
    (214 (list 2 8 6 38 1 8 0 -36 8 24 0 8 0 -8 2 8 -4 8 1 8 0 36 2 8 10 -38 0))

; *0427 29  CYRILLIC CAPITAL LETTER CHE
    (215 (list 2 8 26 2 5 1 8 0 36 2 8 0 -20 1 8 -10 0 10 10 -0x62 8 0 10 6 2 8 6 -2 0))

; *0428 27  CYRILLIC CAPITAL LETTER SHA
    (216 (list 2 8 6 38 1 8 0 -36 8 28 0 8 0 36 2 8 -14 0 1 8 0 -36 2 8 20 -2 0))

; *0429 19  CYRILLIC CAPITAL LETTER SHCHA
    (217 (list 7 216 2 8 -6 2 1 8 4 0 8 0 -8 2 8 6 6 0))

; *042A 16  CYRILLIC CAPITAL LETTER HARD SIGN
    (218 (list 2 8 6 38 1 8 8 0 2 8 -6 -38 7 220 0))

; *042B 30  CYRILLIC CAPITAL LETTER YERU
    (219 (list 2 8 6 38 1 8 0 -36 8 6 0 10 10 0x64 8 -6 0 2 8 24 -20 1 8 0 36 2 8 6 -38 0))

; *042C 22  CYRILLIC CAPITAL LETTER SOFT SIGN
    (220 (list 2 8 6 38 1 8 0 -36 8 10 0 10 10 0x64 8 -10 0 2 8 26 -22 0))

; *042D 35  CYRILLIC CAPITAL LETTER E
    (221 (list 2 5 8 6 2 1 8 10 0 10 10 0x62 8 0 16 10 10 0x02 8 -10 0 2 8 8 -16 1 8 12 0 6 2
 8 32 0 0))

; *042E 40  CYRILLIC CAPITAL LETTER YU
    (222 (list 2 5 8 6 2 1 8 0 36 2 8 0 -16 1 8 12 0 2 8 0 8 1 8 0 -20 10 8 0x44 8 0 20 10 8
 0x04 2 6 8 40 0 0))

; *042F 32  CYRILLIC CAPITAL LETTER YA
    (223 (list 2 5 8 6 2 1 8 10 16 10 10 -0x64 8 10 0 8 0 -36 2 8 0 16 1 8 -10 0 6 2 8 32 0 0))

; *0430 36  CYRILLIC SMALL LETTER A
    (224 (list 2 5 8 28 2 1 10 6 -0x62 8 0 18 8 -10 0 10 6 0x22 8 0 -12 10 6 0x42 8 4 0 10 6
 0x62 6 2 8 34 0 0))

; *0431 18  CYRILLIC SMALL LETTER BE
    (225 (list 7 0x6F 5 2 8 -6 38 1 8 -16 0 8 12 -13 2 6 0))

; *0432 21  CYRILLIC SMALL LETTER VE
    (226 (list 7 0x6F 5 2 8 -22 18 1 8 0 15 10 5 -0x45 8 -5 -5 2 6 0))

; *0433 31  CYRILLIC SMALL LETTER GHE
    (227 (list 2 5 8 7 24 1 12 8 2 -20 12 2 -8 -100 8 -9 -6 12 4 -10 100 12 8 2 15 6 2 8 26 0 0))

; *0434 21  CYRILLIC SMALL LETTER DE
    (228 (list 7 0x6F 5 2 8 -18 38 1 8 6 0 10 6 -0x22 8 0 -14 2 6 0))

; *0435 4  CYRILLIC SMALL LETTER IE
    (229 (list 7 0x65 0))

; *0436 37  CYRILLIC SMALL LETTER ZHE
    (230 (list 2 8 6 2 1 8 8 12 5 8 -8 12 6 8 8 0 5 8 8 12 6 8 8 -12 2 8 -12 0 1 8 0 24 2 8
 18 -26 0))

; *0437 31  CYRILLIC SMALL LETTER ZE
    (231 (list 2 5 8 6 4 1 12 8 -2 20 10 6 0x64 5 10 6 0x64 12 -8 -2 20 6 8 -4 0 2 6 8 26 0 0))

; *0438 22  CYRILLIC SMALL LETTER I
    (232 (list 2 8 6 26 1 8 0 -18 10 6 0x42 8 10 0 8 0 24 2 8 6 -26 0))

; *0439 14  CYRILLIC SMALL LETTER SHORT I
    (233 (list 7 232 5 2 8 -18 38 1 8 8 0 6 0))

; *043A 29  CYRILLIC SMALL LETTER KA
    (234 (list 2 8 6 2 1 8 0 24 2 8 0 -16 1 8 16 16 2 8 -10 -10 1 8 10 -14 2 8 6 -2 0))

; *043B 19  CYRILLIC SMALL LETTER EL
    (235 (list 2 8 6 2 1 8 8 24 8 8 0 8 0 -24 2 8 6 -2 0))

; *043C 22  CYRILLIC SMALL LETTER EM
    (236 (list 2 8 6 2 1 8 0 24 8 10 -12 8 10 12 8 0 -24 2 8 6 -2 0))

; *043D 29  CYRILLIC SMALL LETTER EN
    (237 (list 2 8 6 2 1 8 0 24 2 8 0 -12 1 8 16 0 2 8 0 12 1 8 0 -24 2 8 6 -2 0))

; *043E 4  CYRILLIC SMALL LETTER O
    (238 (list 7 0x6F 0))

; *043F 22  CYRILLIC SMALL LETTER PE
    (239 (list 2 8 6 2 1 8 0 24 8 10 0 10 6 -0x22 8 0 -18 2 8 6 -2 0))

; *0440 28  CYRILLIC SMALL LETTER ER
    (240 (list 2 8 6 -10 1 8 0 36 8 10 0 10 6 -0x22 8 0 -12 10 6 -0x02 8 -10 0 2 8 22 -2 0))

; *0441 25  CYRILLIC SMALL LETTER ES
    (241 (list 2 8 18 26 1 8 -6 0 10 6 0x22 8 0 -12 10 6 0x42 8 6 0 2 8 6 -2 0))

; *0442 30  CYRILLIC SMALL LETTER TE
    (242 (list 2 8 6 2 1 8 0 24 8 18 0 10 6 -0x22 8 0 -18 2 8 -12 0 1 8 0 24 2 8 18 -26 0))

; *0443 33  CYRILLIC SMALL LETTER U
    (243 (list 2 8 6 26 1 8 0 -18 10 6 0x42 8 10 0 2 8 0 24 1 8 0 -30 10 6 -0x02 8 -8 0 2 8
 20 10 0))

; *0444 21  CYRILLIC SMALL LETTER EF
    (244 (list 2 8 18 -10 1 8 0 44 2 8 0 -8 1 10 12 0x20 2 8 18 -26 0))

; *0445 21  CYRILLIC SMALL LETTER HA
    (245 (list 2 8 6 2 1 8 16 24 2 8 -16 0 1 8 16 -24 2 8 6 -2 0))

; *0446 19  CYRILLIC SMALL LETTER TSE
    (246 (list 7 232 2 8 -6 2 1 8 4 0 8 0 -6 2 8 6 4 0))

; *0447 27  CYRILLIC SMALL LETTER CHE
    (247 (list 2 8 6 26 1 8 0 -6 10 6 0x42 8 10 0 2 8 0 12 1 8 0 -24 2 8 6 -2 0))

; *0448 30  CYRILLIC SMALL LETTER SHA
    (248 (list 2 8 6 26 1 8 0 -18 10 6 0x42 8 18 0 8 0 24 2 8 -12 0 1 8 0 -24 2 8 18 -2 0))

; *0449 19  CYRILLIC SMALL LETTER SHCHA
    (249 (list 7 248 2 8 -6 2 1 8 4 0 8 0 -6 2 8 6 4 0))

; *044A 16  CYRILLIC SMALL LETTER HARD SIGN
    (250 (list 2 8 6 26 1 8 4 0 2 8 -6 -26 7 252 0))

; *044B 30  CYRILLIC SMALL LETTER YERU
    (251 (list 2 8 6 26 1 8 0 -24 8 6 0 10 6 0x64 8 -6 0 2 8 20 -12 1 8 0 24 2 8 6 -26 0))

; *044C 22  CYRILLIC SMALL LETTER SOFT SIGN
    (252 (list 2 8 6 26 1 8 0 -24 8 10 0 10 6 0x64 8 -10 0 2 8 22 -14 0))

; *044D 33  CYRILLIC SMALL LETTER E
    (253 (list 2 8 6 2 1 8 10 0 10 6 0x62 8 0 12 10 6 0x02 8 -10 0 2 8 8 -12 1 8 8 0 2 8 6 -14 0))

; *044E 38  CYRILLIC SMALL LETTER YU
    (254 (list 2 8 6 2 1 8 0 24 2 8 0 -12 1 8 10 0 2 8 0 6 1 8 0 -12 10 6 0x44 8 0 12 10 6
 0x04 2 8 18 -20 0))

; *255 30  CYRILLIC SMALL LETTER YA
    (255 (list 2 8 6 2 1 8 8 12 2 8 8 -12 1 8 0 24 8 -10 0 10 6 0x24 8 10 0 2 8 6 -14 0))

; *184 4  CYRILLIC SMALL LETTER IO
    (184 (list 7 0x65 5 2 8 -20 36 1 0x24 2 0xC0 1 0x2C 6 0))

; *185 4  CYRILLIC NUMBER (No)
     (185 (list 2 8 6 2 1 9 0 36 20 -36 0 36 0 0 2 8 6 -38  2 8 2 33 1 10 5 -0x44 8 0 -8 10 5 -0x04 8 0 8 2 8 16 -33 0))

; ktl 1.0 had the Ukrainian letters I i Yi yi Ye ye Ghe-with-upturn here; ktl 1.1 took
; them out - the owner wants the Russian Cyrillic only (2026-12-14). They are kept in
; the development history (tag ktl-1.0), which is not published, should they ever be
; wanted again.

; 2,8,(6,2),1,024,2,0A4,1,8,(0,24),2,8,(6,-38),0
;    (33 (list 2 8 6 2  1 8 0 2  2 8 0 10  1 8 0 24  2 8 6 -38 0))
;    (33 (list (list 6:2 0:2) (list 0:10 0:24)  (list 6:-28)) )	; the last element is where to move in the end
;    (34 (list (list 155:93 156:94) (list 156:93 157:94) ) )
;    (34 (list 2 8 6 30 1 8 2 8 2 8 10 0 1 8 -2 -8 2 8 8 -30 0))
; *36,39,$ DOLLAR SIGN
; 2,8,(14,2),1,8,(0,36),2,8,(8,-6),1,12,(-8,2,16),028,12,(-3,-11,98),8,(10,-6),12,(-3,-11,-98),
; 028,12,(-8,2,-16),2,8,(22,-8),0
;    (36 (list 2 8 14 2 1 8 0 36 2 8 8 -6 1 12 -8 2 16 0x28 12 -3 -11 98 8 10 -6 12 -3 -11 -98  0x28 12 -8 2 -16 2 8 22 -8 0))
; *48,25,0 DIGIT ZERO
; 2,8,(10,4),1,13,(0,32,-32),(8,0,-64),(0,-32,-32),(-8,0,-64),(0,0),2,8,(18,-4),0
;    (48 (list 2 8 10 4 1 13 0 32 -32 8 0 -64 0 -32 -32 -8 0 -64 0 0 2 8 18 -4 0))
; *69,25,E LATIN CAPITAL LETTER E
; 2,8,(22,2),1,9,(-16,0),(0,36),(16,0),(0,0),2,8,(-4,-16),1,0C8,2,8,(22,-22),0
;    (69 (list 2 8 22 2 1 9 -16 0 0 36 16 0 0 0 2 8 -4 -16 1 8 -12 0 2 8 22 -22 0))
; *56,24,8 DIGIT EIGHT
; 2,8,(14,22),1,10,8,060,2,08A,1,10,8,-044,04C,10,8,-004,044,2,8,(22,-14),0
;    (56 (list 2 8 14 22 1 10 8 0x60 2 0x8A 1 10 8 -0x44 0x4C 10 8 -0x04 0x44 2 8 22 -14 0))
; *57,25,9 DIGIT NINE
; 2,8,(10,2),1,11,(108,0,0,18,062),0B4,10,8,004,04C,10,8,042,080,2,8,(6,-18),0
;    (57 (list 2 8 10 2 1 11 108 0 0 18 0x62 0xB4 10 8 0x04 0x4C 10 8 0x42 0x80 2 8 6 -18 0))
; Example with negative code for command 11. Check - in which side the shift goes?
; *167,28 
; 2,8,(6,6),1,11,(108,0,0,6,046),10,6,060,2,0C4,1,11,(0,147,0,6,-066),2,8,(6,-34),0
;    (244 (list 2 8 18 -10 1 8 0 44 2 8 0 -8 1 10 12 0x20 2 8 18 -26 0))	; ф 

))
