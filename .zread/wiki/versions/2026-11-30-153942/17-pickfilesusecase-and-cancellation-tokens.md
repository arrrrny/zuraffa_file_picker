`PickFilesUseCase` is the thinnest object in the picker stack, and understanding it precisely means understanding a distinction that trips up most newcomers: **the picker domain treats "the user dismissed the dialog" as a normal value, while the Zuraffa framework treats "the surrounding task was cancelled" as a control-flow signal.** This page dissects that one-line use case, the `CancelToken` machinery it plugs into, and how the two cancellation concepts coexist without colliding. By the end you will know exactly when a dismissed picker yields an empty result, when it throws, and how to wire a token that cancels a pending pick.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L1-L23)

## The Use Case as a Pure Orchestration Seam

`PickFilesUseCase` extends the framework's generic `UseCase<FilePickResult, FilePickOptions>` and holds a single dependency, the `FilePickerPort`. Its entire `execute` body is two statements: a cancellation checkpoint followed by a delegation to the port. There is no statics, no Flutter, no branching logic — the class exists so that file picking participates in the same use-case lifecycle (hooks, tracing, error wrapping, cancellation) as every other business operation in a Zuraffa application. The class doc states this contract explicitly as **FR-003**: pick files through the port, honoring cancellation, and stay pure.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L7-L23)

The following interaction diagram shows where the use case sits relative to the collaborators it delegates to and the base class it inherits its lifecycle from. The service and the DI container both resolve the same port, so the use case never owns picking logic — it only sequences it.

```mermaid
classDiagram
    class UseCase~T, Params~ {
        <<abstract>>
        +call(Params, CancelToken) Future~Result~
        +execute(Params, CancelToken) Future~T~
    }
    class PickFilesUseCase {
        -FilePickerPort _port
        +execute(FilePickOptions, CancelToken) Future~FilePickResult~
    }
    class FilePickerPort {
        <<interface>>
        +pickFiles(FilePickOptions) Future~FilePickResult~
        +saveFile(FileSaveOptions) Future~String~
        +pickDirectory() Future~String~
    }
    class CancelToken {
        +bool isCancelled
        +cancel(String reason)
        +throwIfCancelled()
        +CancelToken timeout(Duration)
    }
    UseCase <|-- PickFilesUseCase
    PickFilesUseCase --> FilePickerPort : delegates to
    PickFilesUseCase ..> CancelToken : checks before delegating
```

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L10-L22), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33)

## Two Cancellation Concepts That Must Not Be Confused

The single most important idea on this page is that "cancellation" means two structurally different things in this stack, and they surface through two different channels. The **domain** models a dismissed picker as an ordinary return value: `FilePickResult.isCanceled` is a getter over an empty file list, and the port contract's own documentation declares that "cancellation is never an exception." The **framework**, by contrast, models an aborted task as a thrown `CancelledException` that `UseCase.call` converts into a `CancellationFailure`. The use case's `execute` touches both worlds but keeps them separate: it checks the token (framework channel) and then returns whatever the port produces (domain channel).

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L13-L20), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L3-L18)

| Dimension | User dismissed the picker | Task cancelled via `CancelToken` |
|---|---|---|
| Modeled as | A return value (`FilePickResult` with empty `files`) | A thrown `CancelledException` |
| Surfaced by | The port / adapter | `cancelToken.throwIfCancelled()` |
| Detected with | `result.isCanceled` | `catch` / `Result.fold` on `CancellationFailure` |
| Reached through | `execute` returning normally | `execute` throwing before/around delegation |
| Origin of intent | The end user, in the OS dialog | The calling code, via `token.cancel()` |
| Test evidence | `FilePickResult.canceled.isCanceled` is true | `throwsA(isA<CancelledException>())` |

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L11-L18), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L73-L75), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L214-L221)

## Anatomy of `execute`: Checkpoint Then Delegate

The method signature `execute(FilePickOptions params, CancelToken? cancelToken)` receives the token the framework threads through `call`. The first line, `cancelToken?.throwIfCancelled()`, is a cooperative cancellation checkpoint: if the token is already cancelled, it throws before the native dialog is ever opened, avoiding a pointless platform round-trip. The second line returns `_port.pickFiles(params)` directly, so the domain-level "empty result on dismiss" behavior flows back untouched. Because the token is nullable and the check uses the null-aware call, a caller who supplies no token gets no cancellation checking at all — the common case for a fire-and-forget pick.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L15-L22)

```mermaid
flowchart TD
    A[execute params, cancelToken] --> B{cancelToken is null?}
    B -- yes --> D[return port.pickFiles params]
    B -- no --> C{token.isCancelled?}
    C -- yes --> E[throw CancelledException]
    C -- no --> D
    D --> F[FilePickResult: files or empty]
    E --> G[call catches, returns CancellationFailure]
    F --> H[call wraps in Success]
```

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L16-L22), [usecase.dart](packages/zuraffa_file_picker/pubspec.yaml#L15)

## The `CancelToken` Mechanics

`CancelToken` is a small cooperative-cancellation primitive from the Zuraffa core. It carries an `_isCancelled` flag, an optional `_cancelReason`, a broadcast `onCancel` stream, and a parent/child graph. Its `isCancelled` getter is **inherited through the parent chain**, so cancelling a parent cascades to every linked child; `cancel([reason])` sets the flag, emits on the stream, closes it, and recursively cancels children. The method the use case relies on, `throwIfCancelled()`, simply throws `CancelledException(cancelReason ?? 'Operation was cancelled')` when `isCancelled` is true. Cancellation is therefore *cooperative*: nothing is forcibly aborted — the operation only observes the flag at its checkpoints.

Sources: [cancel_token.dart](packages/zuraffa_file_picker/pubspec.yaml#L15)

The token offers several constructors and helpers that shape how a pick can be cancelled:

| Member | Purpose | Relevance to picking |
|---|---|---|
| `cancel([reason])` | Sets the flag and cascades to children | Call when the user navigates away mid-pick |
| `throwIfCancelled()` | Throws if cancelled | The checkpoint inside `execute` |
| `createChild()` / `linkTo(parent)` | Build a cancellation tree | Cancel a whole screen's picks at once |
| `CancelToken.timeout(d)` | Auto-cancels after a duration | Bound how long a dialog may stay open |
| `CancelToken.fromFuture(f)` | Cancels when a future completes | Tie cancellation to another async event |
| `onCancel` stream | Emits on cancellation | Drive UI teardown reactively |
| `Future.withCancellation(token)` | Completes early with `CancelledException` | Wrap the pick future for responsive UI |

Sources: [cancel_token.dart](packages/zuraffa_file_picker/pubspec.yaml#L15)

Because the underlying native dialog cannot be forcibly dismissed by the token, the `withCancellation` extension is the idiomatic way to make a pending pick *appear* to cancel promptly: it races the real future against the token's `onCancel` stream and completes the wrapper with a `CancelledException` while the dialog continues in the background. The extension's own doc is candid about this — "it does not actually cancel the underlying operation, it just makes the future complete early with an error."

Sources: [cancel_token.dart](packages/zuraffa_file_picker/pubspec.yaml#L15)

## How `call` Wraps `execute` Into a `Result`

Callers rarely invoke `execute` directly; the framework's `UseCase.call` is the public entry point (callable as `useCase(params, cancelToken: ...)`). `call` runs blocking pre-hooks, performs its **own** `cancelToken?.throwIfCancelled()` before invoking `execute`, awaits the value, and wraps it in `Result.success`. Crucially, it has a dedicated `on CancelledException` branch that converts the thrown token signal into `Result.failure(CancellationFailure(e.message))` — this is where the framework-channel cancellation becomes a typed, foldable failure rather than an escaping exception. Any other `AppFailure` is reported and dispatched to failure hooks; anything unexpected is wrapped in `UnknownFailure`.

Sources: [usecase.dart](packages/zuraffa_file_picker/pubspec.yaml#L15)

The sequence below traces a cancelled pick through both layers, showing that the token is checked twice (once by `call`, once by `execute`) and that the domain's empty-result path is entirely separate from the token's exception path.

```mermaid
sequenceDiagram
    participant App
    participant UC as PickFilesUseCase
    participant Base as UseCase.call
    participant Port as FilePickerPort
    App->>Base: call(options, cancelToken)
    Base->>Base: throwIfCancelled()
    alt token already cancelled
        Base-->>App: Failure(CancellationFailure)
    else token live
        Base->>UC: execute(options, cancelToken)
        UC->>UC: throwIfCancelled()
        UC->>Port: pickFiles(options)
        alt user dismissed dialog
            Port-->>UC: FilePickResult(empty)
            UC-->>Base: FilePickResult
            Base-->>App: Success(FilePickResult isCanceled)
        else user picked files
            Port-->>UC: FilePickResult(files)
            UC-->>Base: FilePickResult
            Base-->>App: Success(FilePickResult)
        end
    end
```

Sources: [usecase.dart](packages/zuraffa_file_picker/pubspec.yaml#L15), [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L16-L22), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L11-L18)

## Using the Use Case Directly

The behavioral suite demonstrates the three canonical usages. First, `execute` can be called directly with a `null` token to obtain the raw `FilePickResult` and to assert the options the port received. Second, `call` wraps the same result in a `Result`, which you `fold` to branch on success versus failure. Third, a pre-cancelled token makes `execute` throw `CancelledException`, proving the checkpoint fires before delegation. In production the use case is typically resolved from GetIt rather than constructed by hand, because `registerFilePickerDependencies` registers it as a lazy singleton alongside the port and the service.

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L188-L222), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L87-L98)

```dart
// 1. Direct execute with no token — raw domain result.
final result = await useCase.execute(
  const FilePickOptions(type: FileType.image),
  null,
);
if (!result.isCanceled) print(result.files.first.name);

// 2. call() — framework Result you can fold.
await useCase.call(const FilePickOptions()).then((r) => r.fold(
  (picked) => print('picked ${picked.files.length}'),
  (failure) => print('failed: $failure'),
));

// 3. A token that cancels a pending pick.
final token = CancelToken();
final future = useCase.call(const FilePickOptions(), cancelToken: token);
token.cancel('user left'); // -> Failure(CancellationFailure)
```

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L189-L221)

## Where to Go Next

Having established how the use case sequences picking and how the two cancellation channels differ, continue with the surrounding domain model and the platform behavior that this use case ultimately drives. The port contract and its facade are covered in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade); the value semantics of an empty result are expanded in [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths); the entity returned inside the result is detailed in [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization); and the dependency-injection seam that constructs this use case is explained in [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam).