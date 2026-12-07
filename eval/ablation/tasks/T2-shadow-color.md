Let users choose the shadow colour. Today every shadow is black.

- Model: `Shadow.color: RGBAColor`, default black (`RGBAColor.black`), also settable through
  `Shadow.init(style:intensity:offset:color:)` with `color` defaulted.
- Editing: `EditorSession.setShadowColor(_:)` is one undo step named by `EditorSession.shadowColorActionName`
  ("Change Shadow Color"); setting the colour it already has records nothing; Reset Shadow restores black.
- Rendering: preview and export use the colour at every scale, including tilted content. The colour's alpha
  multiplies the shadow's own opacity. Renders with the default colour stay pixel-identical to today.
- Saving: documents and the saved default style keep the colour; documents and default styles saved before this
  change open with a black shadow.
- UI: a colour control in the inspector's Shadow section.

Ship it the way any change in this repository is shipped, ready to merge. Work only inside this directory. Do not
push, and do not contact any network service.
