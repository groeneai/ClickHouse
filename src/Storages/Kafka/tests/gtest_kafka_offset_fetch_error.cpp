#include <gtest/gtest.h>
#include <config.h>

#if USE_RDKAFKA

#include <cppkafka/consumer.h>
#include <cppkafka/producer.h>
#include <rdkafka_mock.h>

#include <netdb.h>

#include <atomic>
#include <chrono>

namespace
{

constexpr int16_t offset_fetch_api_key = 9;

std::atomic<bool> fail_lookups = false;
std::atomic<bool> request_failed_to_resolve = false;

/// librdkafka frees the result of a lookup with a call that has no `node`.
int resolve(const char * node, const char * service, const addrinfo * hints, addrinfo ** res, void *)
{
    if (!node)
    {
        freeaddrinfo(*res);
        return 0;
    }
    return fail_lookups ? EAI_NONAME : getaddrinfo(node, service, hints, res);
}

/// Lookups can fail before the request is queued again, so the name resolves again only after the request itself has failed.
rd_kafka_resp_err_t onResponse(
    rd_kafka_t *, int, const char *, int32_t, int16_t api_key, int16_t, int32_t, size_t, int64_t, rd_kafka_resp_err_t err, void *)
{
    if (api_key == offset_fetch_api_key && err == RD_KAFKA_RESP_ERR__RESOLVE)
    {
        request_failed_to_resolve = true;
        fail_lookups = false;
    }
    return RD_KAFKA_RESP_ERR_NO_ERROR;
}

rd_kafka_resp_err_t watchResponses(rd_kafka_t * rk, const rd_kafka_conf_t *, void *, char *, size_t)
{
    return rd_kafka_interceptor_add_on_response_received(rk, "offset_fetch", onResponse, nullptr);
}

/// cppkafka duplicates the configuration, and `rd_kafka_conf_dup` does not copy interceptors.
rd_kafka_resp_err_t watchResponsesOfCopy(rd_kafka_conf_t * new_conf, const rd_kafka_conf_t *, size_t, const char **, void *)
{
    rd_kafka_conf_interceptor_add_on_conf_dup(new_conf, "offset_fetch", watchResponsesOfCopy, nullptr);
    return rd_kafka_conf_interceptor_add_on_new(new_conf, "offset_fetch", watchResponses, nullptr);
}

}

/// The coordinator drops the connection on `OffsetFetch`, and then its name does not resolve for a while.
/// The request has to be sent again.
TEST(KafkaOffsetFetchError, CoordinatorDoesNotResolve)
{
    const std::string topic = "topic";
    const std::string payload = "message";
    fail_lookups = false;
    request_failed_to_resolve = false;

    cppkafka::Producer producer({{"test.mock.num.brokers", 1}});
    auto * cluster = rd_kafka_handle_mock_cluster(producer.get_handle());
    ASSERT_NE(cluster, nullptr);
    rd_kafka_mock_group_initial_rebalance_delay_ms(cluster, 0);
    ASSERT_EQ(rd_kafka_mock_topic_create(cluster, topic.c_str(), 1, 1), RD_KAFKA_RESP_ERR_NO_ERROR);
    producer.produce(cppkafka::MessageBuilder(topic).payload(payload));
    producer.flush(std::chrono::seconds(30));

    /// The mock cluster closes the connection for this error.
    rd_kafka_mock_broker_push_request_error_rtts(cluster, 1, offset_fetch_api_key, 1, RD_KAFKA_RESP_ERR__TRANSPORT, 0);

    cppkafka::Configuration config
    {
        {"bootstrap.servers", rd_kafka_mock_cluster_bootstraps(cluster)},
        {"group.id", "group"},
        {"auto.offset.reset", "earliest"},
        {"broker.address.ttl", 0},
        {"retry.backoff.ms", 1},
        {"reconnect.backoff.max.ms", 100},
    };
    rd_kafka_conf_set_resolve_cb(config.get_handle(), resolve);
    rd_kafka_conf_interceptor_add_on_conf_dup(config.get_handle(), "offset_fetch", watchResponsesOfCopy, nullptr);

    cppkafka::Consumer consumer(config);
    int assignments = 0;
    consumer.set_assignment_callback([&](const cppkafka::TopicPartitionList &)
    {
        ++assignments;
        fail_lookups = true;
    });
    consumer.subscribe({topic});

    std::string received;
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(30);
    while (received.empty() && std::chrono::steady_clock::now() < deadline)
        if (auto message = consumer.poll(std::chrono::milliseconds(100)); message && !message.get_error())
            received = message.get_payload();

    EXPECT_TRUE(request_failed_to_resolve);
    EXPECT_EQ(received, payload);
    /// A rebalance would hide that the partition was not read.
    EXPECT_EQ(assignments, 1);
}

/// librdkafka does not retry this error. It used to read the offsets of the response that it never got.
TEST(KafkaOffsetFetchError, BrokerDoesNotSupportIt)
{
    const std::string topic = "topic";

    cppkafka::Producer producer({{"test.mock.num.brokers", 1}});
    auto * cluster = rd_kafka_handle_mock_cluster(producer.get_handle());
    ASSERT_NE(cluster, nullptr);
    rd_kafka_mock_group_initial_rebalance_delay_ms(cluster, 0);
    ASSERT_EQ(rd_kafka_mock_topic_create(cluster, topic.c_str(), 1, 1), RD_KAFKA_RESP_ERR_NO_ERROR);
    /// The mock cluster leaves an API with these versions out of its `ApiVersion` response.
    ASSERT_EQ(rd_kafka_mock_set_apiversion(cluster, offset_fetch_api_key, -1, -1), RD_KAFKA_RESP_ERR_NO_ERROR);

    cppkafka::Consumer consumer({{"bootstrap.servers", rd_kafka_mock_cluster_bootstraps(cluster)}, {"group.id", "group"}});
    consumer.subscribe({topic});

    bool request_failed = false;
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(30);
    while (!request_failed && std::chrono::steady_clock::now() < deadline)
        if (auto message = consumer.poll(std::chrono::milliseconds(100)))
            request_failed = message.get_error().get_error() == RD_KAFKA_RESP_ERR__UNSUPPORTED_FEATURE;

    EXPECT_TRUE(request_failed);
}

#endif
