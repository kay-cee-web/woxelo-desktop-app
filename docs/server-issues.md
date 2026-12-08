# Backend problems found by the desktop app's live tests

Found on 3 December 2026 by creating, changing and deleting test items against
`https://api.woxelo.com/api/woxelo-userend`. Each one was seen in a real response. The web dashboard
calls the same routes, so it is affected too.

## Broken: the feature does not work for anyone

| Request | What happens | Cause in the response |
|---|---|---|
| `POST /legal-pages/ai-store`<br>`POST /legal-pages/template/store` | 500. No legal page can be created, from a description or from a template. | `Call to undefined method App\Models\Workspace::hasRoomForLegalPages()` |
| `PUT /blog-posts/{id}` (also `POST` with `_method=PUT`) | 500. No blog post can be edited. | `Method App\Http\Controllers\BlogpostController::update does not exist.` |
| `POST /ada-compliances` | 500. No accessibility widget can be created. | `Unknown column 'num_ada_widgets' in 'SET'` (table `users`) |
| `DELETE /course-categories/{id}` | 500. No course category can be deleted. | `Class "App\Http\Controllers\Course" not found` (a missing import) |
| `DELETE /courses/{id}` | 500 `Delete failed`, for a course created with two lessons, and again after its modules were emptied. | Not given in the response |

Not finished on the server, and it says so: `POST /react-funnels/{slug}/domains` answers 422 "Custom domains
for funnels aren't set up on our side yet", while the funnel builder offers them.

## Wrong result

| Request | What happens |
|---|---|
| `PUT /profile-update/{id}` with an empty `city` | Stores `00000`. Sending `null`, or leaving the field out, does the same. |
| `PUT /profile-update/{id}` with an empty `skills` | Keeps the old text, so it can never be cleared. |
| `GET /help-collections/{livechatId}` | Returns the articles in no order. Sorting by `order_id` would fix "move up" and "move down" on the web, which swap the wrong pair. |

## Stricter than the forms

The desktop app now works around these. The web dashboard still fails on them.

| Request | Refused unless it has |
|---|---|
| `PUT /product-categories/{id}`<br>`PUT /realestate-categories/{id}` | `status`, which the web does not send when editing |
| `POST /products`<br>`POST /realestate-properties` | `other_images`, which the forms present as optional |
| `POST /courses` | `objectives`, `prerequisites`, `cover_image`, `max_students` (at least 1), `tags`, `seo_title`, `seo_description` and `social_share_text` |
| `POST /courses` | A `description` on every module and a `content_url` on every lesson, including text lessons. Both are `NOT NULL` columns, so the error is raw SQL. |

## Error messages

Several 500 responses contain class names, SQL and the server's file paths
(`/home/weviy/api.woxelo.com/woxeloApp/...`), with a stack trace. That is what `APP_DEBUG=true` does.
It should be `false` in production.

## Test items that could not be removed

Please delete these once the two `DELETE` routes work. Both carry the name "ZZ Desktop Test".

- Course 28 (a draft)
- Course categories 13 and 14

## Checking a fix

The desktop repository has the tests. A step that starts working prints
`THE SERVER BUG IS FIXED`:

```
flutter test integration_test/live_crud_content_test.dart -d windows
flutter test integration_test/live_crud_tools_test.dart -d windows
flutter test integration_test/live_crud_builders_test.dart -d windows --dart-define=ONLY=legal
```
