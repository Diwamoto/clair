# MateReply

Where the owner writes to a request.

- From `ClairMateViews.swift` `MateBox`: `panel` at 60% (92% and a soft shadow when focused) at `radius-card`, a `line-edge` edge that turns `line-focus` at 1.5; 16 from the thread's sides and foot. One row, 12 in, lined up at the bottom: +, the words, the model, and send.
- The words are `body`, three lines at least and twelve at most, and look as they will be sent: bold is bold and a list has its dots, with the marks hidden. There is no format strip.
- Send is a 32 circle, `text-primary` once there is something to send. While the Mate works a stop button stands beside it. 「⇧↩ で改行」 shows under the box while there are words.
- Props: `text` or `children` (formatted words), `placeholder`, `focused`, `running`, `terminal` (its input can be shown instead), `model`, `effort`, `style`.
