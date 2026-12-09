"""Markets and quotes (docs/backend/domain-model.md §3 Market; §5.3, §5.5).

A market is one book-independent question about a subject: Bijan Robinson, rushing yards, full game, over. Its line
belongs to each quote, so a ladder of lines shares one market. A quote is written once; a book's change is a new
quote. A spread is a margin threshold for its subject team (team_margin > line), converted once, at ingest.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from decimal import Decimal
from enum import StrEnum
from uuid import UUID

from ..ids import GameId, new_id
from ..league.targets import Horizon, Subject


class Comparator(StrEnum):
    OVER = "over"
    UNDER = "under"
    AT_LEAST = "at_least"
    AT_MOST = "at_most"
    EQUALS = "equals"
    WINS = "wins"


class SettlementRule(StrEnum):
    BOOLEAN_QUESTION = "boolean_question"
    PUSH_AT_LINE = "push_at_line"
    TIE_PUSH = "tie_push"


class MarketStatus(StrEnum):
    OPEN = "open"
    CLOSED = "closed"
    SETTLED = "settled"
    VOID = "void"


class QuoteSide(StrEnum):
    YES = "yes"
    NO = "no"


class QuoteStatus(StrEnum):
    ACTIVE = "active"
    SUSPENDED = "suspended"
    WITHDRAWN = "withdrawn"


class MarketRefusal(ValueError):
    pass


@dataclass(frozen=True, slots=True, order=True)
class Line:
    """A number on the half-point lattice: 24.5, 3, -6.5. Sacks use halves too."""

    value: Decimal

    def __post_init__(self) -> None:
        if (self.value * 2) % 1 != 0:
            raise ValueError(f"not a half-point line: {self.value}")

    @classmethod
    def of(cls, value: float | int | str | Decimal) -> Line:
        return cls(Decimal(str(value)).quantize(Decimal("0.1")))

    def __float__(self) -> float:
        return float(self.value)

    def __str__(self) -> str:
        return format(self.value.normalize(), "f")


@dataclass(frozen=True, slots=True)
class AmericanPrice:
    value: int

    def __post_init__(self) -> None:
        if abs(self.value) < 100:
            raise ValueError(f"not an American price: {self.value}")


@dataclass(frozen=True, slots=True)
class MarketDefinition:
    """The question, without its line: what makes two books' quotes the same market."""

    game: GameId
    subject: Subject
    target: str
    horizon: Horizon
    comparator: Comparator
    settlement: SettlementRule

    def __post_init__(self) -> None:
        if self.settlement is SettlementRule.TIE_PUSH and self.comparator is not Comparator.WINS:
            raise MarketRefusal("only a win question pushes on a tie")
        if self.settlement is SettlementRule.PUSH_AT_LINE and self.comparator not in (
            Comparator.OVER,
            Comparator.UNDER,
        ):
            raise MarketRefusal("only an over or under pushes at its line")

    @property
    def identity(self) -> tuple:
        return (str(self.game), self.subject.key, self.target, self.horizon, self.comparator, self.settlement)


class Market:
    def __init__(
        self,
        definition: MarketDefinition,
        id: UUID | None = None,
        status: MarketStatus = MarketStatus.OPEN,
        void_reason: str | None = None,
    ) -> None:
        self.id = id or new_id()
        self.definition = definition
        self._status = status
        self._void_reason = void_reason

    @property
    def status(self) -> MarketStatus:
        return self._status

    @property
    def open(self) -> bool:
        return self._status is MarketStatus.OPEN

    @property
    def void_reason(self) -> str | None:
        return self._void_reason

    def close(self) -> None:
        """Kickoff: no more pregame quotes."""
        if self._status is MarketStatus.CLOSED:
            return
        if self._status is not MarketStatus.OPEN:
            raise MarketRefusal(f"market {self.id} is {self._status}: it doesn't close")
        self._status = MarketStatus.CLOSED

    def settle(self) -> None:
        if self._status is not MarketStatus.CLOSED:
            raise MarketRefusal(f"market {self.id} is {self._status}: only a closed market settles")
        self._status = MarketStatus.SETTLED

    def void(self, reason: str) -> None:
        if self._status not in (MarketStatus.OPEN, MarketStatus.CLOSED):
            raise MarketRefusal(f"market {self.id} is {self._status}: it can't be voided")
        if not reason.strip():
            raise MarketRefusal("a void says why")
        self._status, self._void_reason = MarketStatus.VOID, reason


@dataclass(frozen=True, slots=True)
class Quote:
    """One book's word on one line and side of a market, as of quoted_at."""

    market: UUID
    book: str
    line: Line
    side: QuoteSide
    price: AmericanPrice
    main: bool
    status: QuoteStatus
    quoted_at: datetime
    id: UUID = field(default_factory=new_id)

    def same_word(self, other: Quote | None) -> bool:
        """Nothing changed since the book's last quote: no new row is worth writing."""
        return other is not None and (self.price, self.main, self.status) == (other.price, other.main, other.status)
