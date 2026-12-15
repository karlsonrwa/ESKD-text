;============================================================================
;  ktl_all.il - the front door of the ktl library: loads its modules from the
;  folder this file is in, then declares the library's version.
;
;  Written in 2026 by Karlson_RWA and Claude (Anthropic AI assistant).
;  SPDX-License-Identifier: MIT - the licence text is the LICENSE file of the repository.
;  afn_form.il and eskd_font.il hold Alexander Akulin's code as well; it keeps
;  Akulin's licence, as their headers say.
;
;  ESKD TEXT (skill\addeskd.il) loads this file by itself (see the bootstrap at the
;  top of the tool), once per Allegro session and again only when the copy in memory
;  is older than the tool needs - and the tool needs the version it ships with, so an
;  older copy left in memory by another install is replaced. Load it by hand only to
;  use the library on its own:
;      skill load("<folder>/lib/ktl_all.il")
;  Which copy is loaded: skill KTL_Version and skill KTL_LibFile.
;
;  VERSION - KTL_Version, MAJOR.MINOR: MINOR adds, MAJOR removes or changes a call.
;  ktlRequire accepts the version a tool asks for or any newer one. The version is
;  set LAST, so a load that fails half way leaves the old version (or none) and
;  the next tool tries again.
;
;  History
;    1.0  (2026-09-24) the helpers of addeskd 3.1, addlayermarker 1.2 and
;         ncpr_cutouts 1.3 moved here: ktl_core.il (general helpers), afn_form.il
;         (Akulin's form builder), eskd_font.il (the ESKD font and its layout).
;    1.1  (2026-12-14) the Ukrainian letters I i Yi yi Ye ye Ghe-with-upturn taken out
;         of the font: Russian Cyrillic only, as the owner wants; 162 glyphs. No
;         call changes - a text with one of them names it in the console and skips it.
;    1.2  (2026-12-14) afn_form.il writes ?fsize's FSIZE line after the field type
;         line, where Allegro's form parser reads it (before, it was dropped with
;         "FSIZE line must appear after fieldtype definition"). E15.
;    1.3  (2026-12-14) the LOW LINE "_" is 22 font units long, not 44, as in the
;         owner's own eskd.il (review 14.12, finding 4); every tool now needs the
;         library it ships with (finding 6), so 1.3 replaces an older ktl in memory.
;    1.4  (2026-12-14) acceptance round 2: eskdTightestGap - the smallest copper gap
;         between any two glyphs of a text (a text on a circle can lie on its own start);
;         ktlCreatePath - one path into a group, nil when Allegro refuses it (at the
;         edge of the design extents it does so without a word in the console).
;    2.0  (2026-12-15) only what ESKD TEXT calls is left: the Layer Marker and
;         ncpr_cutouts went to repositories of their own without this library. Taken
;         out: ktlModules, ktlRegister and its list KTL_Modules, ktlGroupNames,
;         ktlFindAll, ktlLayerShapes, ktlDbUnit, ktlTolerance, ktlSameLen,
;         ktlSamePoint, ktlDist, ktlBBoxCentre, ktlLocalPt, ktlRoundRectPath,
;         ktlErrorText, AFn_formIntSlideBar, AFn_formThumbnail. Comments put right:
;         without a window Allegro does print its SPMHA1 lines for a refused path
;         (1.4 above says it does not); SKILL has atan2 and acos (ktlAtan2 and
;         ktlAcos stay, the layout's numbers were made with them); Akulin's code
;         comes from addeskd.il, the file that carries the licence line.
;    3.0  (2026-12-15) what Allegro and SKILL already have is called directly, as the
;         owner asked: axlGeoRotatePt for ktlRotatePt, atan2 and acos for ktlAtan2 and
;         ktlAcos, axlPI / axlRad360 / axlRadToDeg for KTL_PI, axlGeoGetBBox for
;         ktlBoxUnion and the gap check's own box arithmetic, axlDistance for
;         sqrt( dx*dx + dy*dy), exists for a loop. Those five names are gone, and
;         eskdLayout's ->box is now Allegro's ((minx miny) (maxx maxy)). Measured
;         and kept: ktlPropGet (->prop keeps old values), ktlGroupFind
;         (axlDBFindByName does not answer groups). Against 2.0, every number of
;         876 layouts at full precision: straight text bit for bit, radial text
;         within 1.1e-13 mm; the goldens are byte-equal.
;    3.1  (2026-12-15) for the published repository: the licence lines - our code is
;         under the MIT licence, Akulin's code in afn_form.il and eskd_font.il keeps
;         its own; the note on the Ukrainian letters points at the development history,
;         which is not published. The code is 3.0's.
;============================================================================

KTL_LibFile = nil
errset( KTL_LibFile = get_filename( piport))
KTL_LibDir = if( KTL_LibFile car( axlDMFileParts( KTL_LibFile)) "")

if( KTL_LibDir == ""
then
	printf( "!ERROR - ktl_all.il cannot tell which folder it was loaded from; load it with a full path.\n")
else
	foreach( part '("ktl_core" "afn_form" "eskd_font")
		load( strcat( KTL_LibDir "/" part ".il"))
	)
	KTL_Version = "3.1"
)
