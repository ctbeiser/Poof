# UI Design Guidelines

Prefer UI that prevents mistakes, explains state inline, and avoids interrupting the user unless the interruption is genuinely useful.

## Layout guidelines

- Use at most three font sizes.
- Align related content on a grid. Reserve cards for items that form distinct groups.

## Fonts

Use the macOS system font throughout Poof.

## Controls and copy

- Add a settings button only when needed. Use a gear on the left for an in-view button.
- Add a refresh control only when refreshing adds value. Keep fixed content out of scroll views when it fits.
- Don't use rounded fonts unless you have a really good reason. Favor striking visuals over friendliness.
- Avoid spurious headlines and text annotations. Use only the copy absolutely necessary.

## Validation, Errors, and Success

- Where possible, show errors and success states inline instead of using a toast.
- Where possible, don't allow incorrect inputs. When relevant, validate user input as it's made.
- If a user input isn't valid as typed, but there's a clear intent, it's better to accept the action and normalize the input yourself. If the user needs to know that a change was made, you can provide notice. It can also help to show beforehand that input will be changed on submission, but only if it could make them change something other than what would be adjusted automatically.
- When an action fails, preserve the user's input and current editing context so they can retry or adjust without starting over.

## Empty States and Lists

- When an area shows a list of items, always include a clear and helpful empty state.
- If a user creates some kind of entry but doesn't name it or add any items, it may be better to not persist it until they do. Empty collections usually aren't useful.

## Dialogs, Modals, and Notices

- Dialogs should always use an action verb for their primary action.
- Where possible, dialogs should be understandable by just reading the buttons.
- When showing a modal or notice, avoid showing it too often or too many times. You can store dates on which it was shown in `userFlags`, then check them before showing it again.

## Confirmation and Undo

- When an action is reversible, it's usually better to allow undoing than to show a confirmation. This is only really necessary for actions that can't be undone manually in a simple manner.
- When an action is destructive and needs a confirmation—for example it risks data loss—require confirmation only if it's truly destructive. For example, deleting a moodboard should require a confirmation, but if the moodboard has no items in it, it's safe to delete with one click.

## Item Actions

- When an action is unavailable—for example, it's not implemented on a specific version—choose carefully between hiding it and showing it as unavailable. If it's a feature many people will expect, it's often better to show it as disabled for clarity. If it's more niche—for example, it was only available on very old images—it's better to not show it at all.
