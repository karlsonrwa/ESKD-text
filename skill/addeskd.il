; Use: skill load("<folder>/addeskd.il")        - the lib folder must sit beside this file
; Re-load after an edit (no need to restart the editor) - type in the Allegro command line:
;		skill load("<folder>/addeskd.il")
;		add_eskd						; run it (or use Add - ESKD TEXT)
; The Options pane is rebuilt from the OPTIONS PANE LAYOUT block every time the command runs, so
; edit a number there, re-load, re-run, look. A single value can also be poked without editing
; the file:		skill RS_UI_fieldX = 11
; Menu items added under Add: "ESKD TEXT" (place) and "Edit ESKD TEXT" (edit existing).
;============================================================================
;  Copyright (C) 2012-2020 PCB SOFT.
;  License: Free use and free modification. No support.
;
;  Program Name: addeskd.il
;  Original author: Alexander Akulin. akulin@pcbsoftware.com
;
;  Modified in 2026 by Karlson_RWA and Claude (Anthropic AI assistant). What is left of
;  Akulin's file keeps the licence above; our changes are under the MIT licence
;  (SPDX-License-Identifier: MIT; the text is the LICENSE file of the repository).
;  The changes improve and extend the functionality:
;				- Stroke stitching: continuous pen-down runs are drawn as ONE connected
;				  line/arc path instead of many 2-point segments (cleaner text, no spurious DRCs).
;				- Optional SECOND LAYER: the same text on a second class/subclass (e.g. a
;				  soldermask opening over the copper), with its own line width; both copies
;				  land in the same group, perfectly aligned.
;				- EDIT of existing texts (command EDIT_ESKD / menu "Edit ESKD TEXT"): the text
;				  and its parameters come back from a hidden group property ESKDDATA and can be
;				  changed live in the Options pane; a click moves the text. RMB Done keeps the
;				  change, RMB Cancel puts the text back exactly as it was.
;				  Texts made by the ORIGINAL Rus_String.il (a visible COMMENT property) are
;				  accepted too and converted to the new storage the moment the edit opens.
;				- Groups get short free names (ESKD1, ESKD2, ...); an edit keeps the name.
;				- Optional hover pre-highlight of the text under the cursor when picking for Edit.
;				- RADIAL TEXT: the "Radial text" box - Radius, Inward / Outward. The placement point
;				  is the CENTRE of the circle, so it can be snapped to a hole, via or symbol origin.
;				  A text that does not fit on the circle is refused with its gap in the console:
;				  every two letters must keep the Min pen gap (without it: must not overlap). A
;				  text longer than one turn would lie on its own start, and an inward text near
;				  the centre would close up.
;				- "Min pen gap": keeps at least this much COPPER between neighbouring letters,
;				  from the measured ink of every glyph; looks through spaces.
;				- Align Left / Center / Right: straight text - the point is the start, middle or
;				  end of the text; radial - the first glyph, the whole text or the last glyph is
;				  centred on the axis through the centre.
;				- Track: extra space between every two letters, in design units.
;				- Exact height: the copper of the capitals is exactly the Height (the skeleton is
;				  shrunk by the pen: 0.9*h + pen = Height), for the first layer's pen.
;				- The font is the Russian Cyrillic, Latin, digits and signs of GOST 2.304. A character
;				  it has no glyph for (a Ukrainian letter, degree, plus-minus...) is named in the
;				  console instead of vanishing silently.
;				- The mouse preview shows the text and a box around it (RS_ShowBBox).
;				- All or nothing: when Allegro refuses a stroke - it does so for copper beyond the
;				  edge of the design extents, with an SPMHA1 error line of its own per stroke,
;				  in the window and without one - nothing of the text stays, and the console
;				  says why (an edit leaves the text where it was).
;				- USER SETTINGS below: default layers/widths for both layers, whether the Add
;				  form remembers the last layers used (RS_RememberLayers), hover highlight,
;				  preview box. OPTIONS PANE LAYOUT below: the geometry of the Options pane.
;
;  Purpose:
;				Create Cyrillic ESKD (or any other 8-bit local font) text in Allegro PCB, based on
;				vector fonts SHP type. Text characters are drawn as lines and attached to a group
;				ESKD<N>, which may be moved or deleted (Find pane / Group) or edited with the
;				"Edit ESKD TEXT" command. In the symbol editor the lines belong to the symbol.
;
;  The font, its measured metrics and the layout live in lib\eskd_font.il, the form builder
;  in lib\afn_form.il, general helpers in lib\ktl_core.il - loaded from the lib folder beside
;  this file (see the bootstrap below). Which copies are loaded: skill RS_ToolFile and
;  skill KTL_LibFile.
;
;  Allegro versions tested: 24.1 and 25.1 (headless test suites, both versions);
;  the Options pane and the mouse loops only by hand. Written for 17.4 and later.
;
;  History:
;    1.4  PCB SOFT original.
;    2.1  stitching, second layer, edit with ESKDDATA, preview box, radial text.
;    2.2..2.9  measured metrics, min pen gap, exact radial spacing, Oops, free group names.
;    3.1  Options pane in titled boxes; reload-safe menu; old Rus_String texts editable.
;    4.0  (2026-09-24) the font, layout and form builder moved to lib\ (shared with the
;         Layer Marker); the line no longer drifts after '&', '?', 's'; Align, Track,
;         Exact height; Ukrainian letters; unknown characters named; true Cancel in Edit;
;         Done ends the Edit pick; an edit keeps the group's name; the Add form can
;         remember the last layers; 225 deg in the angle list (was 235); ESKDv4 storage
;         (reads v2, v3 and the original COMMENT); tested in 24.1 and 25.1.
;    4.1  (2026-12-14) the header no longer promises Ukrainian letters: ktl 1.1 took them
;         out of the font - Russian Cyrillic only, as the owner wants. The code is 4.0's.
;    4.2  (2026-12-14) the Options pane's widths act (E15): numeric fields RS_UI_numW, the
;         String field RS_UI_stringW, both as the field's own width; no FSIZE lines, which
;         Allegro used to drop with "FSIZE line must appear after fieldtype definition".
;         RS_UI_radioW is gone. With the defaults the pane looks as before.
;    4.3  (2026-12-14) independent review of 14.12: without lib\ the tool prints what to copy
;         and the allegro.ilinit that loads it goes on (before, the load error stopped it);
;         it needs ktl 1.3, the library it ships with, so an older copy in memory is
;         replaced; beside the refusal of an old library no false "did not load" line;
;         the conversion of an original Rus_String text is _RSConvertLegacy, tested with
;         Oops in Edit; Known limitations written down; "_" is shorter (ktl 1.3).
;    4.4  (2026-12-14) acceptance round 2: the two limitations of 4.3 are refusals now - a
;         radial text whose letters would come closer than the Min pen gap (or overlap), and
;         a text Allegro does not take whole at the edge of the design extents, are not
;         drawn and the console says why; RMB Cancel in Add takes back the last text placed
;         even after a click that drew nothing; the pane and the mouse loop are
;         _RSOpenPane and _RSEnterPoint, so the tests run RS_start itself. Needs ktl 1.4.
;    4.5  (2026-12-15) needs ktl 2.0, which keeps only what this tool calls; the tool
;         no longer registers itself (ktlModules is gone: skill RS_ToolFile and skill
;         KTL_LibFile say which copies are loaded); the header no longer names the
;         Layer Marker and ncpr_cutouts, which went to repositories of their own. The
;         drawing code is 4.4's.
;    4.6  (2026-12-15) needs ktl 3.0, which calls what Allegro and SKILL already have
;         (axlGeoRotatePt, atan2, acos, axlPI, axlDistance, axlGeoGetBBox) instead of its
;         own copies; the preview box takes the layout's box in Allegro's own form, through
;         _RSBoxOutline, which the tests reach. What lands in the database is 4.5's:
;         the goldens are byte-equal, radial points move by at most 1.1e-13 mm.
;    4.7  (2026-12-15) for the published repository: the licence lines - our changes are
;         under the MIT licence, what is left of Akulin's file keeps its own; the note on all
;         or nothing no longer says Allegro is silent without a window (it prints its
;         SPMHA1 lines there too). Needs ktl 3.1. The code is 4.6's.
;
;============================================================================
;
;  Installation: copy this file AND the lib folder beside it into one folder, e.g.
;				<cdssite>/pcb/skill/eskd   or   <home>/pcbenv/eskd
;				and add to allegro.ilinit:
;				 load("<that folder>/addeskd.il")
;
;  Use in Allegro:
;				Add - ESKD TEXT: place a new text.
;					Type the text (Cyrillic ok) and set the parameters in the Options pane.
;					RMB menu (stock order): Done, Oops, Cancel.
;					  Done finishes the command (F6 does the same). The popup cannot SHOW key
;					  hints: its labels are dispatched as "pop <label>" commands and must stay
;					  single words.
;					  Oops takes back the last text placed, repeat to step further back (Add
;					  mode only). The system F8 "oops" cannot reach it.
;					  Cancel removes the last text and exits. F9 (system "cancel") also ends
;					  the command but keeps the last text - axlEnterPoint reports no difference.
;				Add - Edit ESKD TEXT: click the text; change anything in the Options pane - it
;					redraws in place; click to move it; RMB Done keeps, RMB Cancel restores.
;				To move, rotate or delete the whole text - set the Filter pane selector to Group.
;				Rotating the group is not recommended; set the angle in the Options pane instead.
;
;============================================================================
;  The SHP type font format (just the text file):
;
; *33,17,! EXCLAMATION MARK			; code 33, contains 17 points, "!"
; 2,8,(6,2),1,024,2,0A4,1,8,(0,24),2,8,(6,-38),0
;					; 2 - pen up, 8 - pen move to 6,2, 1 - pen down,
;					; 024 - draw 2 steps up
;					; 2 up, 0A4 move 10 steps up
;					; 1 down, 8 move 0,24
;					; 2 up, 8 move to 6, -38
;					; 0 - end
; This can be imported to the following list:
;    (33 (list 2 8 6 2 1 0x24 2 0xA4 1 8 0 24 2 8 6 -38 0))
;
;============================================================================

;---- the shared library: lib\ktl_all.il beside this file -----------------------------------
; Loaded once per session, and again only when the copy in memory is older than this tool
; needs. get_filename( piport) answers only while this file is being read.
RS_ToolFile = nil
errset( RS_ToolFile = get_filename( piport))
; A missing or broken lib\ must not raise: an uncaught load error stops this file and the
; allegro.ilinit that loads it (review 14.12, finding 3). Then one line says what to copy.
RS_KtlNeed = "3.1"
RS_LibFile = RS_ToolFile && strcat( car( axlDMFileParts( RS_ToolFile)) "/lib/ktl_all.il")
unless( boundp( 'KTL_Version) && getd( 'ktlVersionAtLeast) && ktlVersionAtLeast( KTL_Version RS_KtlNeed)
	when( RS_LibFile && isFile( RS_LibFile)
		errset( load( RS_LibFile) t)
	)
)
; ktlRequire names an older library itself; this line is for no library at all
RS_LibOk = getd( 'ktlRequire) && ktlRequire( "ESKD TEXT" RS_KtlNeed)
unless( getd( 'ktlRequire)
	printf( "!ERROR - ESKD TEXT is not available: lib/ktl_all.il did not load from beside %L.\n" RS_ToolFile)
	printf( "         Copy the whole skill folder, lib\\ included, and load the tool again.\n")
)

; command parameters (initial)
  defvar(RS_mirror, 		nil)
; ======================= USER SETTINGS =======================
; Set RS_HoverHighlight to nil to switch the hover pre-highlight (and its console
; messages) off; t = highlight the text under the cursor while picking it for Edit.
  defvar(RS_HoverHighlight, 	t)
; Draw a bounding box around the text in the dynamic (mouse) preview.
  defvar(RS_ShowBBox, 		t)
; Defaults for the Add form (Edit restores the stored values instead).
  defvar(RS_DefClass, 		"ETCH")			; 1st layer class
  defvar(RS_DefSubclass, 	"TOP")			; 1st layer subclass
  defvar(RS_DefWidth, 		0.2)			; 1st layer line width
  defvar(RS_DefClass2, 		"BOARD GEOMETRY")	; 2nd layer class
  defvar(RS_DefSubclass2, 	"SOLDERMASK_TOP")	; 2nd layer subclass
  defvar(RS_DefWidth2, 		0.3)			; 2nd layer line width
; t: the defaults above apply to the first Add of the session; after that the Add form opens
; with the layers and widths of the last text placed. nil: the defaults, every time.
  defvar(RS_RememberLayers, 	t)
; ============================================================

; ==================== OPTIONS PANE LAYOUT ====================
; Everything about the shape of the Options pane lives here. These are PLAIN ASSIGNMENTS, not
; defvar, on purpose: they are re-applied on every load, so the edit / reload / look cycle is
;     1. change a number below
;     2. in the Allegro command line:   skill load("<folder>/addeskd.il")
;     3. re-run the command:            add_eskd
; You can also poke a single value from the command line without touching the file, e.g.
;     skill RS_UI_fieldX = 11
; and just re-run add_eskd - the pane is rebuilt from these values every time it opens.
;
; Units are FORM units, x grows to the right, y downwards. Beware: they are NOT pixels, and a
; character of label text is narrower than one unit, which is why labels look further from their
; fields than the numbers suggest.
RS_UI_boxX      = 1		; group box left edge
RS_UI_boxW      = 28	; group box width. Right edge = boxX + boxW; past about 37 the Options
						; pane grows a horizontal scrollbar
RS_UI_labelX    = 3		; labels ("String:", "Height:", ...)
RS_UI_fieldX    = 9		; where every field starts. Cannot go far below 9 or the longest
						; label runs into it
RS_UI_fieldW    = 16	; width of the popups (class, subclass, Align)
RS_UI_numW      = 8		; width of the numeric fields. Past 8 Allegro hardly widens them: 8
						; drew 100 screen px, 10, 12 and 24 all 106 (25.1, 14.12.2026, also
						; with the units column moved away); 4 and 6 drew 53 and 77
RS_UI_stringW   = 16	; width of the String field, the same way: 16 and 24 both drew 106 px.
						; The fields take no FSIZE: in the Options pane an FSIZE makes a
						; fillin a box three times as tall (see ?fsize in lib\afn_form.il)
RS_UI_unitsX    = 20	; the mm / deg / "max N chars" column
RS_UI_radio2X   = 20	; the second radio button (Outward)
RS_UI_rowStep   = 2		; rows between ordinary controls
RS_UI_popStep   = 3		; rows after a popup - they are taller than the rest
RS_UI_boxPadTop = 1		; rows between a box title and its first control
RS_UI_boxGap    = 0		; extra rows between one box and the next
; A group box declared at (gy h) really ends at gy + h - 2 - measured on 17.4, not guessed. So a
; box holding contents down to gy+N needs h = N + boxSlack to leave a row of padding, and the
; next box starts at gy + h. Only touch this if the boxes stop fitting their contents.
RS_UI_boxSlack  = 3
RS_UI_maxChars  = 80	; characters the String field accepts (the ESKDDATA property could hold
						; roughly 460, so this is a UI limit, not a storage one)
; ============================================================

  defvar(RS_text_size, 		3.0)
  defvar(RS_text_line_width, 	0.2)
  defvar(RS_layer2_on, 		nil)			; is the 2nd layer enabled
  defvar(RS_class2, 		nil)
  defvar(RS_subclass2, 		nil)
  defvar(RS_class, 		nil)
  defvar(RS_subclass, 		nil)
  defvar(RS_text_layer2, 	"etch/top")
  defvar(RS_text_line_width2, 	0.3)		; individual line width for the 2nd layer
  defvar(RS_text_layer, 	"etch/top")
  defvar(RS_text_rotate, 	0.0)
  defvar(RS_radial, 		nil)			; =t to lay the text out along an arc
  defvar(RS_radius, 		0.0)			; arc radius (always positive); the copper edge of the text lies on it
  defvar(RS_arcdir, 		1)				; 1 = Inward (letter tops point to the centre, "chalice")
										; -1 = Outward (tops point away from the centre, "rainbow")
  defvar(RS_mingap_on, 		nil)			; =t to enforce a minimum copper gap between letters
  defvar(RS_mingap, 		0.15)			; that gap, in design units (edge of copper to edge of copper)
  defvar(RS_txtJust,		"Left")			; "Left" | "Center" | "Right"
  defvar(RS_tracking,		0.0)			; extra advance between letters, design units
  defvar(RS_exactHeight,	nil)			; =t: the capitals' copper is exactly RS_text_size tall
  defvar(RS_text, 			"TEXT")
  defvar(RS_formID, 		nil)

  defvar(RS_EditMode		nil)				; =t when the text is in editing mode
  defvar(RS_id				nil)				; the id of the text group
  defvar(RS_Cancel			nil)				; =t when the user pressed Cancel
  defvar(RS_placed			nil)				; texts placed by THIS invocation, newest first (for Oops)
  defvar(RS_editPoint		nil)				; absolute placement point (for edit / redraw)
  defvar(RS_legacyPending	nil)				; =t while an old COMMENT-format text awaits conversion
  defvar(RS_AddMemory		nil)				; the layers of the last text placed (RS_RememberLayers)
  RS_ScriptVersion = "4.7"		; plain assignment: a reload must report the version it loaded

;---- menu parameters
defvar(RS_CommandName1, "ADD_ESKD")
defvar(RS_CommandVisible1, "ESKD TEXT")
defvar(RS_CommandName2, "EDIT_ESKD")
defvar(RS_CommandVisible2, "Edit ESKD TEXT")

;---- menu insertion: above the stock "Text" item of Add, once (a reload must not add copies)
procedure( RS_menuTrig1( t_menufile)
	ktlMenuInsertOnce( "add text"
		list( list( RS_CommandVisible1 RS_CommandName1) list( RS_CommandVisible2 RS_CommandName2)) t)
)

when( RS_LibOk
	axlCmdRegister( RS_CommandName1 'RS_start ?cmdType "interactive" ?undo t)
	axlCmdRegister( RS_CommandName2 'RusString_edit ?cmdType "interactive" ?undo t)
	RS_menuTrig1( "none")
	ktlMenuTrigger( 'RS_menuTrig1)
	ktlBanner( "Russian / ESKD Text script" RS_ScriptVersion)
	ktlCheckAllegro( "ESKD TEXT" '(24.1 25.1))
)

/****************************************************************/
/***** The text: style, drawing, storage ************************/
/****************************************************************/
; The widest pen in use: both copies are spaced for it, so they line up.
procedure( _RSPenMax()
	max( RS_text_line_width if( RS_layer2_on RS_text_line_width2 0.0))
)

procedure( _RSJust()
	if( member( RS_txtJust '("Center" "Right")) RS_txtJust "Left")
)

; The font library's style from the RS_* state, for a copy drawn with 'width'.
procedure( _RSStyle( width)
	eskdStyle( ?size RS_text_size ?width width ?pen _RSPenMax() ?rotate RS_text_rotate
		?mirror RS_mirror ?just _RSJust() ?tracking (RS_tracking || 0.0)
		?exact RS_exactHeight ?exactPen RS_text_line_width
		?gapOn RS_mingap_on ?gap (RS_mingap || 0.0)
		?radial RS_radial ?radius (RS_radius || 0.0) ?arcdir RS_arcdir)
)

; Draw one copy of 'text' on 'layer' with 'width' into 'group' (nil = no group).
; Size, rotation, mirror and layout come from the RS_* state, so two calls at the same point align.
; Returns how many strokes Allegro refused (0 = all made).
procedure( _RSDrawStringOnLayer( text mypoint layer width group)
	let( ((lost 0))
		foreach( path eskdStringPaths( text mypoint _RSStyle( width))
			unless( ktlCreatePath( path layer group)  lost = lost + 1)
		)
		lost
	)
)

; A radial text must fit on its circle: every two letters keep the Min pen gap, or at least
; do not overlap. The layout spaces neighbours only, so a text longer than one turn lies on
; its own start (R 3 inward, height 2: 642.7 degrees, -0.200) and an inward text near the
; centre closes up. The layout itself falls short of the gap by up to 0.0011 at a pen of 0.2
; (25.1, radii 2.5..40), so pen/40 is allowed. Returns t, or nil after saying why.
procedure( _RSFitsCircle( mypoint)
	let( (need hit)
		need = if( RS_mingap_on (RS_mingap || 0.0) 0.0)
		hit = and( RS_radial
			eskdTightestGap( RS_text mypoint _RSStyle( RS_text_line_width) need - _RSPenMax()/40.0))
		when( hit
			printf( "!WARNING - on a radius of %g letters %d and %d come %.3f apart (%s); the text does not fit - nothing drawn. A larger radius or a shorter text.\n"
				RS_radius cadr( hit) + 1 caddr( hit) + 1 car( hit)
				if( RS_mingap_on sprintf( nil "Min pen gap %g" need) "they overlap"))
		)
		!hit
	)
)

; A free name for a new text group.
procedure( _RSNextGroupName()
	ktlGroupFreeName( "ESKD")
)

; The form -> the RS_* state: the second layer and the text. The layers and widths are
; tracked by RS_formAction as they change.
procedure( _RSReadForm()
	let( (mp_txt)
		RS_layer2_on = axlFormGetField( RS_formID "layer2on")
		when( RS_layer2_on
			RS_text_line_width2 = axlFormGetField( RS_formID "linwidth2")
		)
		mp_txt = axlFormGetField( RS_formID "text")
		if( mp_txt && (mp_txt != "")
		then RS_text = mp_txt
		else unless( RS_EditMode  RS_text = "")
		)
		t
	)
)

; Draw RS_text with the current state at 'mypoint', into 'group' - emptied first, so an edit
; keeps the group, its name and its property - or into a new group when 'group' is nil.
; Stores the text and its parameters in the group's ESKDDATA property. Returns the group,
; or nil when there was nothing to draw.
procedure( _RSDrawText( mypoint group)
	prog( (bad prop_str mark fresh lost)
		unless( stringp( RS_text) && (RS_text != "")  return( nil))
		when( RS_exactHeight && !eskdHeightEffective( _RSStyle( RS_text_line_width))
			printf( "!WARNING - Exact height needs a height larger than the line width (%g is not above %g); nothing drawn.\n"
				RS_text_size RS_text_line_width)
			return( nil)
		)
		unless( _RSFitsCircle( mypoint)  return( nil))
		bad = eskdUnsupported( RS_text)
		when( bad
			printf( "!WARNING - the ESKD font has no glyph for %L - left out of the text.\n" buildString( bad ""))
		)
		RS_text_layer = strcat( RS_class "/" RS_subclass)
		when( RS_layer2_on  RS_text_layer2 = strcat( RS_class2 "/" RS_subclass2))
		prop_str = RS_ConvToHex( RS_text car( mypoint) cadr( mypoint))
;---- all or nothing: a stroke Allegro refuses takes the whole text back, and an edit's old
; strokes come back with it
		mark = axlDBTransactionStart()
		fresh = !group
		if( group
		then ktlGroupClear( group)
		else group = ktlGroupCreate( "ESKD")
		)
		lost = _RSDrawStringOnLayer( RS_text mypoint RS_text_layer RS_text_line_width group)
		when( RS_layer2_on
			lost = lost + _RSDrawStringOnLayer( RS_text mypoint RS_text_layer2 RS_text_line_width2 group)
		)
		when( lost > 0
			cond(
				( mark  axlDBTransactionRollback( mark))
				( fresh  ktlGroupDelete( group))
			)
			printf( "!WARNING - Allegro refused %d stroke(s) of the text - is its copper beyond the edge of the design extents (Setup - Design Parameters - Extents)? Nothing drawn%s.\n"
				lost cond( (fresh "") (mark "; the text stays as it was") (t "; use Undo")))
			return( nil)
		)
		when( group
			unless( ktlPropSet( group "ESKDDATA" prop_str)
				printf( "!WARNING - could not attach the ESKDDATA property to the group.\n")
			)
		)
		when( mark  axlDBTransactionCommit( mark))
		RS_editPoint = mypoint
		return( group)
	)
)

; Add mode: read the form, draw a new text at 'mypoint'. Returns its group.
procedure( _RSCreateText( mypoint)
	_RSReadForm()
	_RSDrawText( mypoint nil)
)

;---- the stored parameters ------------------------------------------------------------------
; v4: "ESKDv4", '#'-delimited. Fields 0..13 as v2/v3 (mirror size width rotate px py just
; layer2 class subclass class2 subclass2 width2 hex-text), then radial radius arcdir mingapOn
; mingap (v3) and tracking exact (v4). Every later field is optional to the reader, so v2 and
; v3 payloads read as they always did. The text is cp1251 bytes, two hex digits each.
procedure( RS_ConvToHex( text, px, py)
	let( (string)
		string = "ESKDv4"
		string = strcat( string, sprintf( nil, "#%d", if( RS_mirror 1 0)))
		string = strcat( string, sprintf( nil, "#%f", RS_text_size))
		string = strcat( string, sprintf( nil, "#%f", RS_text_line_width))
		string = strcat( string, sprintf( nil, "#%f", RS_text_rotate))
		string = strcat( string, sprintf( nil, "#%f", px))
		string = strcat( string, sprintf( nil, "#%f", py))
		string = strcat( string, sprintf( nil, "#%s", _RSJust()))
		string = strcat( string, sprintf( nil, "#%d", if( RS_layer2_on 1 0)))
		string = strcat( string, sprintf( nil, "#%s", (RS_class || "-")))
		string = strcat( string, sprintf( nil, "#%s", (RS_subclass || "-")))
		string = strcat( string, sprintf( nil, "#%s", (RS_class2 || "-")))
		string = strcat( string, sprintf( nil, "#%s", (RS_subclass2 || "-")))
		string = strcat( string, sprintf( nil, "#%f", RS_text_line_width2))
		string = strcat( string, "#")
		foreach( char parseString( text "")
			string = strcat( string, sprintf( nil, "%02x", charToInt( stringToSymbol( char))))
		)
		string = strcat( string, sprintf( nil, "#%d", if( RS_radial 1 0)))
		string = strcat( string, sprintf( nil, "#%f", (RS_radius || 0.0)))
		string = strcat( string, sprintf( nil, "#%d", RS_arcdir))
		string = strcat( string, sprintf( nil, "#%d", if( RS_mingap_on 1 0)))
		string = strcat( string, sprintf( nil, "#%f", (RS_mingap || 0.0)))
		string = strcat( string, sprintf( nil, "#%f", (RS_tracking || 0.0)))
		string = strcat( string, sprintf( nil, "#%d", if( RS_exactHeight 1 0)))
		string
	)
)

; Two hex digits per byte -> the string. Stops at the first pair that is not hex: there
; fscanf answers 0, leaves the port where it is and the variable as it was (measured in
; 24.1), and 0 is TRUE in SKILL - up to 3.1 a bad first pair fed nil to intToChar (an
; error) and a bad pair after good ones repeated the last character forever.
procedure( _RSHexToText( hexpart)
	let( ((string "") port n num)
		when( stringp( hexpart)
			port = instring( hexpart)
			while( (n = fscanf( port "%2x" num)) && (n > 0) && integerp( num)
				string = strcat( string intToChar( num))
			)
			close( port)
		)
		string
	)
)

procedure( RS_ConvFromHex( text)
	let( (body fields)
		body = substring( text, 7)				; skip the 6-char "ESKDvN" tag
		fields = parseString( body "#")
		RS_mirror           = (atoi( nth( 0 fields)) == 1)
		RS_text_size        = atof( nth( 1 fields))
		RS_text_line_width  = atof( nth( 2 fields))
		RS_text_rotate      = atof( nth( 3 fields))
		RS_editPoint        = list( atof( nth( 4 fields)), atof( nth( 5 fields)))
		RS_txtJust          = if( member( nth( 6 fields) '("Center" "Right")) nth( 6 fields) "Left")
		RS_layer2_on        = (atoi( nth( 7 fields)) == 1)
		RS_class            = nth( 8 fields)
		RS_subclass         = nth( 9 fields)
		RS_class2           = nth( 10 fields)
		RS_subclass2        = nth( 11 fields)
		RS_text_line_width2 = atof( nth( 12 fields))
		RS_radial           = (nth( 14 fields) && (atoi( nth( 14 fields)) == 1))	; v3 on
		RS_radius           = if( nth( 15 fields) atof( nth( 15 fields)) 0.0)
		; arc direction: field 16. Older payloads encoded it as the SIGN of the radius.
		RS_arcdir           = if( nth( 16 fields) atoi( nth( 16 fields)) if( RS_radius < 0.0 -1 1))
		RS_radius           = abs( RS_radius)
		RS_mingap_on        = (nth( 17 fields) && (atoi( nth( 17 fields)) == 1))
		RS_mingap           = if( nth( 18 fields) atof( nth( 18 fields)) 0.15)
		RS_tracking         = if( nth( 19 fields) atof( nth( 19 fields)) 0.0)	; v4 on
		RS_exactHeight      = (nth( 20 fields) && (atoi( nth( 20 fields)) == 1))
		_RSHexToText( nth( 13 fields))
	)
)

; Texts made by the ORIGINAL Rus_String.il keep their data in a VISIBLE group property COMMENT:
;     "ESKD<m> <size> <width> <rotate> <dx> <dy> <justify> <hextext>"
; where <m> is the mirror flag (0/1), (dx dy) is the offset from the placement point to the
; bBox corner of the group's FIRST member line (that is how the original recovered the point on
; edit), <justify> was recorded but never used by the original's layout, and <hextext> is the
; text, two hex digits per cp1251 byte. The layer was not stored at all - it is read back from
; the first member line. Fills the same globals as RS_ConvFromHex; second layer / radial /
; min-gap / tracking / exact height are switched off (the original had none of them).
; Returns the decoded text, or nil when the string cannot be parsed - it is scanned into locals
; first, so a corrupt COMMENT leaves the state alone.
procedure( _RSLegacyFromHex( txt grp)
; prog, for the early returns; its local list takes bare symbols only
	prog( (port n num mm size width rot dx dy just text p0 lay parts)
		unless( stringp( txt) && (strlen( txt) > 5)  return( nil))
		mm = 0  size = 0.0  width = 0.0  rot = 0.0  dx = 0.0  dy = 0.0  just = "Left"
		port = instring( substring( txt 5))			; skip "ESKD"; the mirror digit follows
		n = fscanf( port "%d %f %f %f %f %f %s " mm size width rot dx dy just)
		unless( integerp( n) && (n >= 7)
			close( port)
			return( nil)
		)
		text = ""
		while( (n = fscanf( port "%2x" num)) && (n > 0) && integerp( num)
			text = strcat( text intToChar( num))
		)
		close( port)
		p0 = nil
		errset( p0 = car( car( grp->groupMembers)->bBox))
		unless( p0 && (text != "")  return( nil))
		RS_mirror          = (mm == 1)
		RS_text_size       = size
		RS_text_line_width = width
		RS_text_rotate     = rot
		RS_txtJust         = "Left"
		RS_editPoint       = list( car( p0) - dx, cadr( p0) - dy)
		lay = nil
		errset( lay = car( grp->groupMembers)->layer)	; legacy stored no layer - take the members'
		when( stringp( lay)
			parts = parseString( lay "/")
			when( cadr( parts)
				RS_class    = car( parts)
				RS_subclass = cadr( parts)
			)
		)
		RS_layer2_on   = nil
		RS_radial      = nil
		RS_mingap_on   = nil
		RS_tracking    = 0.0
		RS_exactHeight = nil
		return( text)
	)
)

/****************************************************************/
/***** Edit *****************************************************/
/****************************************************************/
; The pick of the text to edit, as a loop over events that says how it ended:
;   (pick dbid) - an object was clicked;  (done nil) - Done / F6;  (cancel nil) - Cancel / Esc.
; eventFn gives the next event (a DPL with ->type and ->xy), selectFn the object at a point or
; nil. The command passes axlEnterEvent and axlSingleSelectPoint wrappers; the tests pass
; scripted ones. Up to 3.1 Done ended the pick with nothing and the command asked again -
; only Cancel could leave it.
procedure( _RSPickLoop( eventFn selectFn)
	prog( (ev hit cur)
		cur = nil
		while( t
			ev = funcall( eventFn)
			case( ev->type
				( MOVE
					hit = funcall( selectFn ev->xy)
					unless( hit == cur
						when( cur  errset( axlDehighlightObject( cur)))
						cur = hit
						when( cur  errset( axlHighlightObject( cur)))
					)
				)
				( PICK
					hit = funcall( selectFn ev->xy)
					when( hit
						when( cur  errset( axlDehighlightObject( cur)))
						return( list( 'pick hit))
					)
				)
				( DONE
					when( cur  errset( axlDehighlightObject( cur)))
					return( list( 'done nil))
				)
				( CANCEL
					when( cur  errset( axlDehighlightObject( cur)))
					return( list( 'cancel nil))
				)
			)
		)
	)
)

; Allegro exposes no "prehighlight" API; with RS_HoverHighlight the MOVE events drive it.
procedure( _RSEditEvent()
	axlEnterEvent( if( RS_HoverHighlight '(PICK MOVE) '(PICK)) "Choose the ESKD text - click it" nil)
)

; What is under the cursor, with the find filter _RSchooseText set: LINES + GROUPS, so a
; line of a text comes back as its whole group.
procedure( _RSEditSelect( xy)
	let( (hit)
		hit = nil
		axlClearSelSet()
		errset( when( axlSingleSelectPoint( xy)  hit = car( axlGetSelSet())))
		hit
	)
)

procedure( _RSchooseText()
	let( (oldFilter mypopup res)
		oldFilter = _EXsaveFindFilter()
		axlClearSelSet()
		axlSetFindFilter( ?enabled list( "NOALL" "LINES" "GROUPS") ?onButtons list( "LINES" "GROUPS"))
		mypopup = axlUIPopupDefine( nil list( list( "Done" 'RS_MyDone) list( "Cancel" 'RS_MyCancel)))
		axlUIPopupSet( mypopup)
		res = _RSPickLoop( '_RSEditEvent '_RSEditSelect)
		axlUIPopupSet( nil)
		_EXrestoreFindFilter( oldFilter)
		res
	)
)

procedure( _EXsaveFindFilter()
	list( axlGetFindFilter( nil) axlGetFindFilter( t))
)

procedure( _EXrestoreFindFilter( OldFilter "l")
	axlSetFindFilter( ?enabled "NOALL" ?onButtons "NOALL")
	when( car( OldFilter)  axlSetFindFilter( ?enabled car( OldFilter)))
	when( cadr( OldFilter)  axlSetFindFilter( ?onButtons cadr( OldFilter)))
	t
)

; Pick an existing ESKD text, recover its text and parameters from the stored property, and
; re-open the Options form in edit mode on the same spot. The whole edit is ONE transaction:
; RMB Cancel rolls it back to the text as it was (measured: a rollback brings a deleted group
; back, in 24.1 and 25.1), Done commits it.
procedure( RusString_edit()
	prog( (res id txt legacy mark)
		RS_EditMode = nil
		RS_Cancel = nil
		unless( RS_LibOk  return( nil))
		res = _RSchooseText()
		unless( car( res) == 'pick
			RS_Cancel = nil
			return( nil)
		)
		id = cadr( res)
		txt = ktlPropGet( id "ESKDDATA")					; 2.2+: hidden ESKDDATA property
		unless( txt  errset( txt = id->name))				; interim 2.x builds: payload in the group name
		legacy = ktlPropGet( id "COMMENT")					; the original Rus_String.il
		cond(
			( stringp( txt) && (strlen( txt) > 7) && (strncmp( txt "ESKDv" 5) == 0)
				RS_text = RS_ConvFromHex( txt)
				RS_id = id
			)
			( stringp( legacy) && (strlen( legacy) > 5) && (strncmp( legacy "ESKD" 4) == 0)
			  && (strncmp( legacy "ESKDv" 5) != 0)
				RS_text = _RSLegacyFromHex( legacy id)
				unless( RS_text
					printf( "This group carries an old ESKD COMMENT, but it could not be parsed.\n")
					return( nil)
				)
				printf( "Old Rus_String text recognised - it will be converted to the new format.\n")
				RS_legacyPending = t
				RS_id = id
			)
			( t
				printf( "The selected object is not an ESKD text.\n")
				when( stringp( txt)  printf( "  (group name: %s)\n" txt))
				return( nil)
			)
		)
		mark = axlDBTransactionStart()
		RS_EditMode = t
		RS_start( t)
		RS_EditMode = nil
		RS_legacyPending = nil
		if( RS_Cancel
		then
			if( mark && axlDBTransactionRollback( mark)
			then printf( "Edit cancelled - the text is back as it was.\n")
			else printf( "!WARNING - the edit could not be rolled back; use Undo.\n")
			)
		else
			when( mark  axlDBTransactionCommit( mark))
		)
		RS_Cancel = nil
		return( t)
	)
)

/****************************************************************/
/***** The Options pane *****************************************/
/****************************************************************/
; The layers the Add form opens with: the USER SETTINGS defaults, or - with RS_RememberLayers
; - those of the last text placed. Edit restores the stored ones instead.
procedure( _RSInitLayers( editMode)
	unless( editMode
		if( RS_RememberLayers && RS_AddMemory
		then
			RS_class            = nth( 0 RS_AddMemory)
			RS_subclass         = nth( 1 RS_AddMemory)
			RS_class2           = nth( 2 RS_AddMemory)
			RS_subclass2        = nth( 3 RS_AddMemory)
			RS_text_line_width  = nth( 4 RS_AddMemory)
			RS_text_line_width2 = nth( 5 RS_AddMemory)
			RS_layer2_on        = nth( 6 RS_AddMemory)
		else
			RS_class            = RS_DefClass
			RS_subclass         = RS_DefSubclass
			RS_class2           = RS_DefClass2
			RS_subclass2        = RS_DefSubclass2
			RS_text_line_width  = RS_DefWidth
			RS_text_line_width2 = RS_DefWidth2
		)
	)
	t
)

procedure( _RSRememberLayers()
	RS_AddMemory = list( RS_class RS_subclass RS_class2 RS_subclass2
		RS_text_line_width RS_text_line_width2 RS_layer2_on)
	t
)

; Write the Options pane's form definition to port p. The whole pane is built from the
; OPTIONS PANE LAYOUT block - no bare numbers below. Box heights are derived from the row
; steps, so changing rowStep or popStep moves the contents AND resizes the boxes around them.
; Widths: a fillin's own width argument (RS_UI_numW, RS_UI_stringW), a popup's ENUMSET
; (RS_UI_fieldW). No control gets an FSIZE: in the Options pane it makes a fillin a tall box
; and, on a checkbox, rescales the whole pane sideways (see ?fsize in lib\afn_form.il).
procedure( _RSBuildForm( p)
	let( (units h2 ht hr hg gy (x 0) (y 1))
		AFn_formHeader( p, 44, "Add Russian Text")
		AFn_formPopupDefine( p, "ANGLES", '(0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0))
		AFn_formPopupDefine( p, "subclass2", '("-"))	; own popup for the 2nd layer so it is independent of the 1st
		AFn_formPopupDefine( p, "JUSTIFY", '("Left" "Center" "Right"))
		units = car( AFn_getDesignUnits())
; box heights: padTop + the rows the contents take, + boxSlack (see the note in the layout block)
		h2 = RS_UI_boxPadTop + RS_UI_rowStep + 2*RS_UI_popStep + RS_UI_boxSlack			; Second layer
		ht = RS_UI_boxPadTop + 5*RS_UI_rowStep + RS_UI_popStep + RS_UI_boxSlack			; Text
		hr = RS_UI_boxPadTop + 2*RS_UI_rowStep + RS_UI_boxSlack							; Radial text
		hg = RS_UI_boxPadTop + RS_UI_rowStep + RS_UI_boxSlack								; Min pen gap

; ---- active layer (kept outside a box, as every stock Options pane does) ----
		AFn_formText( p, "Active Class and Subclass:", x + 1, y), y = y + RS_UI_rowStep
		AFn_formPop( p, "class", "CLASS", RS_UI_fieldX, y, RS_UI_fieldW, ?options "prettyprint"), y = y + RS_UI_popStep
		AFn_formColor( p, "subcolour", x + 2, y, 2, 1)
		AFn_formPop( p, "usersubclass", "subclass", RS_UI_fieldX, y, RS_UI_fieldW ?options "prettyprint ownerdrawn"), y = y + RS_UI_popStep
		AFn_formRealFillin( p, "linwidth", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Width:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX), y = y + RS_UI_popStep

; ---- Second layer ----
		gy = y
		AFn_formGroup( p, "Second layer", RS_UI_boxX, gy, RS_UI_boxW, h2)
		y = gy + RS_UI_boxPadTop
		AFn_formChecklistItem( p, "layer2on", RS_UI_labelX, y, "Enable"), y = y + RS_UI_rowStep
		AFn_formPop( p, "class2", "CLASS", RS_UI_fieldX, y, RS_UI_fieldW, ?options "prettyprint"), y = y + RS_UI_popStep
		AFn_formColor( p, "subcolour2", x + 2, y, 2, 1)
		AFn_formPop( p, "usersubclass2", "subclass2", RS_UI_fieldX, y, RS_UI_fieldW ?options "prettyprint ownerdrawn"), y = y + RS_UI_popStep
		AFn_formRealFillin( p, "linwidth2", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Width:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX)
		y = gy + h2 + RS_UI_boxGap

; ---- Text ----
		gy = y
		AFn_formGroup( p, "Text", RS_UI_boxX, gy, RS_UI_boxW, ht)
		y = gy + RS_UI_boxPadTop
		AFn_formStrFillin( p, "text", RS_UI_stringW, RS_UI_maxChars, RS_UI_labelX, y, ?title "String:",
			?x2 RS_UI_fieldX)
		AFn_formText( p, sprintf( nil, "max %d chars", RS_UI_maxChars), RS_UI_unitsX, y), y = y + RS_UI_rowStep
		AFn_formRealFillin( p, "txtsize", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Height:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX), y = y + RS_UI_rowStep
		AFn_formChecklistItem( p, "exacth", RS_UI_labelX, y, "Exact height"), y = y + RS_UI_rowStep
		AFn_formRealFillin( p, "rotate", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Rotate:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?maxVal 359.0, ?units "deg", ?unitsX RS_UI_unitsX, ?pop "ANGLES"), y = y + RS_UI_rowStep
		AFn_formChecklistItem( p, "mirror", RS_UI_labelX, y, "Mirror"), y = y + RS_UI_rowStep
		AFn_formText( p, "Align:", RS_UI_labelX, y)
		AFn_formPop( p, "just", "JUSTIFY", RS_UI_fieldX, y, RS_UI_fieldW), y = y + RS_UI_popStep
		AFn_formRealFillin( p, "tracking", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Track:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX)
		y = gy + ht + RS_UI_boxGap

; ---- Radial text ----
		gy = y
		AFn_formGroup( p, "Radial text", RS_UI_boxX, gy, RS_UI_boxW, hr)
		y = gy + RS_UI_boxPadTop
		AFn_formChecklistItem( p, "radial", RS_UI_labelX, y, "Enable"), y = y + RS_UI_rowStep
		AFn_formRealFillin( p, "radius", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Radius:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX), y = y + RS_UI_rowStep
; the pane sizes a control from its TEXT (no FSIZE, see above), and a selected radio re-measures
; slightly wider - so reserve the room in the text itself with trailing spaces
		AFn_formChecklistItem( p, "dirin", RS_UI_labelX, y, "Inward   ", ?radioLabel "arcdir")
		AFn_formChecklistItem( p, "dirout", RS_UI_radio2X, y, "Outward   ", ?radioLabel "arcdir")
		y = gy + hr + RS_UI_boxGap

; ---- Min pen gap ----
		gy = y
		AFn_formGroup( p, "Min pen gap", RS_UI_boxX, gy, RS_UI_boxW, hg)
		y = gy + RS_UI_boxPadTop
		AFn_formChecklistItem( p, "mingapon", RS_UI_labelX, y, "Enable"), y = y + RS_UI_rowStep
		AFn_formRealFillin( p, "mingap", RS_UI_numW, 7, RS_UI_labelX, y, ?title "Gap:", ?fillInX RS_UI_fieldX,
			?minVal 0, ?units units, ?unitsX RS_UI_unitsX)
		y = gy + hg + RS_UI_boxGap

		AFn_formEnd( p)
		y
	)
)

; Fill the fields from the RS_* state (the defaults, the remembered layers, or an edited text).
procedure( _RSFillForm( form)
	AFn_formSetLayerFields( form, "class", "usersubclass", "subcolour", RS_class, RS_subclass)
	AFn_formLayerSubColour( form, "class", "usersubclass", "subcolour")
	axlFormSetField( form, "mirror", RS_mirror)
	axlFormSetField( form, "radial", RS_radial)
	axlFormSetField( form, "radius", RS_radius)
	axlFormSetField( form, "dirin", (RS_arcdir == 1))
	axlFormSetField( form, "dirout", (RS_arcdir == -1))
	_RSGrayFields( form, list( "radius" "dirin" "dirout"), RS_radial)	; grey while Radial text is off
	axlFormSetField( form, "mingapon", RS_mingap_on)
	axlFormSetField( form, "mingap", RS_mingap)
	_RSGrayFields( form, list( "mingap"), RS_mingap_on)
	axlFormSetField( form, "txtsize", RS_text_size)
	axlFormSetField( form, "exacth", RS_exactHeight)
	axlFormSetField( form, "linwidth", RS_text_line_width)
	AFn_formSetLayerFields( form, "class2", "usersubclass2", "subcolour2", RS_class2, RS_subclass2)
	AFn_formLayerSubColour( form, "class2", "usersubclass2", "subcolour2")
	axlFormSetField( form, "layer2on", RS_layer2_on)
	axlFormSetField( form, "linwidth2", RS_text_line_width2)
	axlFormSetField( form, "rotate", RS_text_rotate)
	axlFormSetField( form, "just", _RSJust())
	axlFormSetField( form, "tracking", RS_tracking)
	axlFormSetField( form, "text", RS_text)
	_RSGrayLayer2( form, RS_layer2_on)		; grey 2nd-layer fields if the checkbox is off
	t
)

; enable/grey fields together with their checkbox (axlFormSetFieldEditable exists in 24.1/25.1;
; the getd keeps an older Allegro working without it)
procedure( _RSGrayFields( formID fields active)
	when( getd( 'axlFormSetFieldEditable)
		foreach( f fields
			axlFormSetFieldEditable( formID f active)
		)
	)
	t
)

procedure( _RSGrayLayer2( formID active)
	_RSGrayFields( formID list( "class2" "usersubclass2" "subcolour2" "linwidth2") active)
)

; A legacy (COMMENT-format) text is re-created in the new storage as soon as its edit opens,
; so the conversion happens even if the user just looks and presses Done without changing
; anything; the old group goes, the new one takes its place in RS_id. A procedure of its own
; so a test can reach it - RS_start needs the pane and the mouse (review 14.12, finding 7).
procedure( _RSConvertLegacy()
	let( (id)
		when( RS_legacyPending && RS_id
			_RSReadForm()
			id = _RSDrawText( RS_editPoint nil)
			when( id
				ktlGroupDelete( RS_id)
				RS_id = id
				printf( "Converted to the new ESKD format.\n")
			)
			RS_legacyPending = nil
		)
		RS_id
	)
)

; The command's window side: the Options pane, the RMB menu, the mouse preview. Kept apart
; from RS_start, so the headless tests run RS_start itself with a stand-in for it.
procedure( _RSOpenPane()
	let( (p fn mp)
;---- create the mini-form. b_reload = t: ministatus forms are CACHED by default, which would pin
; the pane to what it looked like the first time this session. arg5 t_restrict MUST be a string.
		p = AFn_formOpenFile()
		fn = get_filename( p)
		_RSBuildForm( p)
		axlDMClose( p)
		RS_formID = axlMiniStatusLoad( gensym(), fn, 'RS_formAction, nil, "", t)
		_RSFillForm( RS_formID)
		axlFormDisplay( RS_formID)

;---- right mouse button menu, in the stock Allegro order: Done, Oops, Cancel.
; The labels MUST stay single plain words: Allegro dispatches a popup pick through the command
; line as "pop <label>", so a label with spaces breaks the lookup. F6/F9 send the system
; "done"/"cancel" (F9 keeps the last text, unlike RMB Cancel); F8 "oops" is tied to Allegro's
; transaction model and cannot reach our stack-based Oops.
		mp = axlUIPopupDefine( nil list( list( "Done" 'RS_MyDone) list( "Oops" 'RS_MyOops) list( "Cancel" 'RS_MyCancel)))
		axlUIPopupSet( mp)

		_RSCreateCursor( RS_formID)
		axlControlRaise( 'options)
		axlFormSetActiveField( RS_formID "text")
		t
	)
)

; The next click of the mouse loop, nil when the user ends it (RMB Done or Cancel, F6, F9).
procedure( _RSEnterPoint( prompt)
	axlEnterPoint( ?prompts list( prompt) ?gridSnap t)
)

procedure( RS_start( @optional (EditMode nil))
	prog( (mypoint id)
		unless( RS_LibOk && ktlRequire( "ESKD TEXT" RS_KtlNeed)  return( nil))
;---- set the initial text value
		RS_EditMode = EditMode					; sync global (RS_formAction reads it)
		unless( EditMode
			RS_text = "TEXT"
			RS_id = nil
			RS_placed = nil
		)
		RS_Cancel = nil
		_RSInitLayers( EditMode)				; before the pane: it shows these layers
		_RSOpenPane()
		if( EditMode
		then
			printf( "Edit the ESKD text in the Options pane; click to move it. RMB: Done keeps the change, Cancel puts the text back as it was.\n")
			_RSConvertLegacy()
			when( RS_id  axlSingleSelectObject( RS_id->groupMembers))
			while( (mypoint = _RSEnterPoint( "Edit Text - adjust in Options; click to move; RMB Done"))
				_RSReadForm()
				_RSDrawText( mypoint RS_id)
				when( RS_id  axlSingleSelectObject( RS_id->groupMembers))
				_RSCreateCursor( RS_formID)
			)
		else
			printf( "Enter the text in the Options pane...\n")
			while( (mypoint = _RSEnterPoint( "Add Text - enter XY point"))
				printf( "Draw text '%s' at XY = %f %f\n", RS_text, car( mypoint), cadr( mypoint))
				id = _RSCreateText( mypoint)
				when( id								; a click that drew nothing leaves RS_id alone
					RS_id = id
					RS_placed = cons( id RS_placed)		; remember it, so Oops can take it back
					_RSRememberLayers()
				)
				_RSCreateCursor( RS_formID)
			)
		)

;---- Cancel in Add takes the last text placed back - the top of the Oops stack, whatever the
; clicks after it did (in Edit, RusString_edit rolls the edit back)
		when( RS_Cancel && RS_placed && !EditMode
			ktlGroupDelete( car( RS_placed))
			RS_placed = cdr( RS_placed)
			RS_id = nil
		)
		axlClearDynamics()
		return( t)
	)
)

/************************************************************************************/
/*** The mouse preview: the text itself and a box around it                      ****/
/************************************************************************************/
; The preview's box: the layout's ink box ((minx miny) (maxx maxy)), padded by margin on
; every side and turned as the text is turned - five points, the first one again at the
; end. Apart from _RSCreateCursor, so the tests reach it without a window.
procedure( _RSBoxOutline( box margin rot mirror)
	let( (x0 y0 x1 y1)
		x0 = xCoord( car( box)) - margin
		y0 = yCoord( car( box)) - margin
		x1 = xCoord( cadr( box)) + margin
		y1 = yCoord( cadr( box)) + margin
		foreach( mapcar xy list( x0:y0 x1:y0 x1:y1 x0:y1 x0:y0)
			axlGeoRotatePt( rot xy 0:0 mirror)
		)
	)
)

procedure( _RSCreateCursor( formID)
	let( (text rot mirror style lay box margin mypath)
		axlClearDynamics()
		text = axlFormGetField( formID, "text")
		rot = RS_text_rotate
		mirror = RS_mirror
		if( (text == nil) || (text == "")
		then
			mypath = axlPathStart( list(
				0:0
				axlGeoRotatePt( rot 0:0 0:0 mirror)
				axlGeoRotatePt( rot RS_text_size*0.5:0 0:0 mirror)
				axlGeoRotatePt( rot RS_text_size*0.5:RS_text_size 0:0 mirror)
				axlGeoRotatePt( rot 0:RS_text_size 0:0 mirror)
				0:0))
			axlAddSimpleMoveDynamics( 0:0 mypath "path" ?ref_point 0:0)
		else
			style = _RSStyle( RS_text_line_width)
			lay = eskdLayout( text 0:0 style)
			foreach( g lay->glyphs
				foreach( path eskdGlyphPaths( g style)
					axlAddSimpleMoveDynamics( 0:0 path "path" ?ref_point 0:0)
				)
			)
; the box is the ink of every glyph, padded by half of the WIDEST stroke in use
			box = lay->box
			when( RS_ShowBBox && box
				margin = _RSPenMax() / 2.0
				mypath = axlPathStart( _RSBoxOutline( box margin rot mirror))
				axlAddSimpleMoveDynamics( 0:0 mypath "path" ?ref_point 0:0)
			)
		)
		t
	)
)

/***********************************************/
/*** Get the changed value from Options form ***/
/***********************************************/
; A height the layout can use: a positive number.
procedure( _RSValidSize( v)
	numberp( v) && (v > 0.0)
)

defun( RS_formAction (form)
 let( (class subclass subclasses v (Change_Flag nil))
  case( form->curField
    ("mirror", RS_mirror = axlFormGetField( form, "mirror"), Change_Flag = t)
    ("radial", RS_radial = axlFormGetField( form, "radial"), _RSGrayFields( form, list( "radius" "dirin" "dirout"), RS_radial), Change_Flag = t)
    ("radius", RS_radius = axlFormGetField( form, "radius"), Change_Flag = t)
    ("dirin", RS_arcdir = 1, Change_Flag = t)
    ("dirout", RS_arcdir = -1, Change_Flag = t)
    ("mingapon", RS_mingap_on = axlFormGetField( form, "mingapon"), _RSGrayFields( form, list( "mingap"), RS_mingap_on), Change_Flag = t)
    ("mingap", RS_mingap = axlFormGetField( form, "mingap"), Change_Flag = t)
    ("txtsize",
      v = axlFormGetField( form, "txtsize")
      if( _RSValidSize( v)
      then RS_text_size = v, Change_Flag = t
      else
        printf( "!WARNING - the height must be above 0; kept %g.\n" RS_text_size)
        axlFormSetField( form, "txtsize", RS_text_size)
      )
    )
    ("exacth", RS_exactHeight = axlFormGetField( form, "exacth"), Change_Flag = t)
    ("linwidth", RS_text_line_width = axlFormGetField( form, "linwidth"), Change_Flag = t)
    ("layer2on", RS_layer2_on = axlFormGetField( form, "layer2on"), _RSGrayLayer2( form, RS_layer2_on), Change_Flag = t)
    ("linwidth2", RS_text_line_width2 = axlFormGetField( form, "linwidth2"), Change_Flag = t)
    ("class2",
      class = AFn_formInterpretClassPopField( axlFormGetField( form, "class2"))
      axlBuildSubclassPopup( form, "usersubclass2", class)
      subclasses = sort( axlGetParam( strcat( "paramLayerGroup:", class))->groupMembers, 'alphalessp)
      subclass = car( setof( sub, subclasses, axlIsVisibleLayer( strcat( class, "/", sub))) || subclasses)
      axlFormSetField( form, "usersubclass2", subclass)
      AFn_formLayerSubColour( form, "class2", "usersubclass2", "subcolour2")
      RS_class2 = class
      RS_subclass2 = subclass
      Change_Flag = t
    )
    ("usersubclass2", AFn_formLayerSubColour( form, "class2", "usersubclass2", "subcolour2"), RS_class2 = AFn_formInterpretClassPopField( axlFormGetField( form, "class2")), RS_subclass2 = axlFormGetField( form, "usersubclass2"), Change_Flag = t)
    ("subcolour2", AFn_formLayerSubColour( form, "class2", "usersubclass2", "subcolour2", t))
    ("rotate", RS_text_rotate = axlFormGetField( form, "rotate"), Change_Flag = t)
    ("just", RS_txtJust = axlFormGetField( form, "just"), Change_Flag = t)
    ("tracking", RS_tracking = axlFormGetField( form, "tracking"), Change_Flag = t)
    ("class",
      class = AFn_formInterpretClassPopField( axlFormGetField( form, "class"))
      axlBuildSubclassPopup( form, "usersubclass", class)
      subclasses = sort( axlGetParam( strcat( "paramLayerGroup:", class))->groupMembers, 'alphalessp)
      subclass = car( setof( sub, subclasses, axlIsVisibleLayer( strcat( class, "/", sub))) || subclasses)
      axlFormSetField( form, "usersubclass", subclass)
      AFn_formLayerSubColour( form, "class", "usersubclass", "subcolour")
      RS_class = class
      RS_subclass = subclass
      Change_Flag = t
    )
    ("usersubclass", AFn_formLayerSubColour( form, "class", "usersubclass", "subcolour"), RS_class = AFn_formInterpretClassPopField( axlFormGetField( form, "class")), RS_subclass = axlFormGetField( form, "usersubclass"), Change_Flag = t)
    ("subcolour", AFn_formLayerSubColour( form, "class", "usersubclass", "subcolour", t))
; an emptied String field keeps the last text: in Edit it must not wipe the text being edited
    ("text", v = axlFormGetField( form, "text"), when( v && (v != "")  RS_text = v), Change_Flag = t)
  )

;--- a new value: in Edit redraw the text in place, and keep the mouse preview in step in both modes
  when( Change_Flag
	when( RS_EditMode && RS_id
		_RSReadForm()
		_RSDrawText( RS_editPoint RS_id)		; the same group: its name and property stay
		axlSingleSelectObject( RS_id->groupMembers)
	)
	_RSCreateCursor( form)
  )
))

/*****************************************/
/*** TERMINATING FUNCTIONS ***/
/*****************************************/
; Oops - take back the last text placed by this command, one at a time. The enter loop is left
; running, so the user can carry on placing. Does nothing in Edit mode (the stack there holds
; texts from a PREVIOUS Add - hands off; RMB Cancel restores the edited text).
(defun RS_MyOops ()
	let( (grp)
		if( RS_placed && !RS_EditMode
		then
			grp = car( RS_placed)
			RS_placed = cdr( RS_placed)
			ktlGroupDelete( grp)
			RS_id = car( RS_placed)
			printf( "Oops - the last ESKD text has been removed.\n")
		else
			printf( "Oops - nothing to take back.\n")
		)
	)
	nil)

(defun RS_MyCancel ()
	RS_Cancel = t
	axlClearDynamics()
	axlCancelEnterFun()
	axlUIPopupSet( nil)
	nil)

(defun RS_MyDone ()
	axlClearDynamics()
	axlFinishEnterFun()
	axlUIPopupSet( nil)
	nil)
